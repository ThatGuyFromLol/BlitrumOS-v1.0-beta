; First SMP milestone: start enabled ACPI processors and park them safely.
; The scheduler remains BSP-only until its task state is made per-CPU.

bits 64

section .text

global multicore_init
global init_multicore
global ap_kernel_main

extern acpi_get_lapic_count
extern acpi_get_lapic_info
extern gdt_init
extern idt_init
extern lapic_get_id
extern lapic_init
extern lapic_send_ipi
extern serial_log

MAX_CPUS equ 64
AP_STACK_SIZE equ 16384
AP_TRAMPOLINE_LIMIT equ 0x100000

; RCX = executable trampoline physical address from BootInfo +0x48.
; RAX = number of processors that entered the AP idle loop (including BSP).
multicore_init:
init_multicore:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    mov [rel trampoline_page], rcx
    mov dword [rel ap_count], 1
    mov byte [rel multicore_initialized], 0

    test rcx, rcx
    jz .no_trampoline
    test rcx, 0xFFF
    jnz .no_trampoline
    cmp rcx, AP_TRAMPOLINE_LIMIT
    jae .no_trampoline

    mov rax, cr3
    mov rdx, rax
    shr rdx, 32
    jnz .unsupported_cr3
    mov [rel trampoline_cr3], eax
    mov rax, cr4
    mov [rel trampoline_cr4], eax
    mov ecx, 0xC0000080
    rdmsr
    and eax, 0xFFFFFBFF
    or eax, 0x00000100
    mov [rel trampoline_efer_low], eax
    mov [rel trampoline_efer_high], edx

    call lapic_get_id
    mov r13d, eax

    call acpi_get_lapic_count
    cmp rax, 1
    jbe .complete
    mov r14d, eax
    xor r15d, r15d

.cpu_loop:
    cmp r15d, r14d
    jae .complete

    mov ecx, r15d
    call acpi_get_lapic_info
    cmp rax, -1
    je .next_cpu
    cmp eax, r13d
    je .next_cpu
    mov ebx, eax

    ; Copy and patch the position-independent low-memory startup page.
    mov r12, [rel trampoline_page]
    lea rsi, [rel ap_trampoline_start]
    mov rdi, r12
    mov ecx, ap_trampoline_end - ap_trampoline_start
    rep movsb

    mov eax, [rel trampoline_cr3]
    mov [r12 + ap_tramp_cr3_imm], eax
    mov eax, [rel trampoline_cr4]
    mov [r12 + ap_tramp_cr4_imm], eax
    mov eax, [rel trampoline_efer_low]
    mov [r12 + ap_tramp_efer_low_imm], eax
    mov eax, [rel trampoline_efer_high]
    mov [r12 + ap_tramp_efer_high_imm], eax
    lea eax, [r12 + ap_trampoline_gdt - ap_trampoline_start]
    mov [r12 + ap_tramp_gdtr_base], eax
    lea eax, [r12 + ap_trampoline_pm_entry - ap_trampoline_start]
    mov [r12 + ap_tramp_pm_far_offset], eax
    lea eax, [rel ap_long_mode_entry]
    mov [r12 + ap_tramp_lm_far_offset], eax

    mov [rel ap_boot_stack_index], r15d

    ; INIT assert, INIT deassert, then two Startup IPIs as required by xAPIC.
    mov ecx, ebx
    mov edx, 0x0000C500
    call lapic_send_ipi
    call startup_delay

    mov ecx, ebx
    mov edx, 0x00008500
    call lapic_send_ipi
    call startup_delay

    mov r12d, [rel trampoline_page]
    shr r12d, 12
    and r12d, 0xFF
    or r12d, 0x00000600
    mov ecx, ebx
    mov edx, r12d
    call lapic_send_ipi
    call startup_delay_short
    mov ecx, ebx
    mov edx, r12d
    call lapic_send_ipi

    ; Wait boundedly for this AP to finish its low-memory trampoline.
    mov eax, [rel ap_count]
    inc eax
    mov r12d, eax
    mov ecx, 20000000
.wait_ap:
    cmp [rel ap_count], r12d
    jae .ap_started
    pause
    dec ecx
    jnz .wait_ap

    lea rdi, [rel msg_ap_timeout]
    call serial_log
    jmp .return_count

.ap_started:
    jmp .next_cpu

.next_cpu:
    inc r15d
    jmp .cpu_loop

.complete:
    mov byte [rel multicore_initialized], 1
    lea rdi, [rel msg_multicore_ready]
    call serial_log
    jmp .return_count

.no_trampoline:
    lea rdi, [rel msg_no_trampoline]
    call serial_log
    jmp .return_count

.unsupported_cr3:
    lea rdi, [rel msg_cr3_limit]
    call serial_log

.return_count:
    mov eax, [rel ap_count]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; Delay loops are deliberately conservative while the BSP has interrupts off.
startup_delay:
    mov ecx, 10000000
.loop:
    pause
    dec ecx
    jnz .loop
    ret

startup_delay_short:
    mov ecx, 300000
.loop:
    pause
    dec ecx
    jnz .loop
    ret

; Called on each AP after the trampoline installs a private stack.
ap_long_mode_entry:
    mov eax, [rel ap_boot_stack_index]
    imul rax, AP_STACK_SIZE
    lea rsp, [rel ap_stacks]
    add rsp, rax
    add rsp, AP_STACK_SIZE
    and rsp, -16
    jmp ap_kernel_main

ap_kernel_main:
    cli
    and rsp, -16
    call gdt_init
    call idt_init
    call lapic_init
    test eax, eax
    jz .ap_halt
    lock inc dword [rel ap_count]

.ap_idle:
    sti
    hlt
    jmp .ap_idle

.ap_halt:
    cli
    hlt
    jmp .ap_halt

; Flat binary trampoline copied into the UEFI-allocated executable page.
; Patch sites are offsets from ap_trampoline_start and are filled by the BSP.
section .rodata
align 16
ap_trampoline_start:
bits 16
    cli
    cld
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7000
    lgdt [cs:ap_trampoline_gdtr - ap_trampoline_start]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    db 0x66, 0xEA
ap_tramp_pm_far_offset:
    dd 0
    dw 0x08

bits 32
ap_trampoline_pm_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov eax, 0x11223344
ap_tramp_cr4_imm equ $ - ap_trampoline_start - 4
    mov cr4, eax
    mov eax, 0x11223344
ap_tramp_cr3_imm equ $ - ap_trampoline_start - 4
    mov cr3, eax
    mov ecx, 0xC0000080
    mov eax, 0x11223344
ap_tramp_efer_low_imm equ $ - ap_trampoline_start - 4
    mov edx, 0x11223344
ap_tramp_efer_high_imm equ $ - ap_trampoline_start - 4
    wrmsr
    mov eax, cr0
    or eax, 0x80000001
    mov cr0, eax
    db 0xEA
ap_tramp_lm_far_offset:
    dd 0
    dw 0x18

bits 64
align 8
ap_trampoline_gdtr:
    dw ap_trampoline_gdt_end - ap_trampoline_gdt - 1
    dd 0
ap_tramp_gdtr_base equ $ - ap_trampoline_start - 4

align 8
ap_trampoline_gdt:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
    dq 0x00AF9A000000FFFF
ap_trampoline_gdt_end:
ap_trampoline_end:

section .bss
alignb 16
ap_count:
    resd 1
multicore_initialized:
    resb 1
alignb 8
trampoline_page:
    resq 1
trampoline_cr3:
    resd 1
trampoline_cr4:
    resd 1
trampoline_efer_low:
    resd 1
trampoline_efer_high:
    resd 1
ap_boot_stack_index:
    resd 1
alignb 16
ap_stacks:
    resb MAX_CPUS * AP_STACK_SIZE

section .rodata
msg_multicore_ready:
    db "BLITRUM SMP: AP startup complete; APs parked (scheduler is BSP-only).", 10, 0
msg_no_trampoline:
    db "BLITRUM SMP: low-memory executable trampoline unavailable; BSP only.", 10, 0
msg_cr3_limit:
    db "BLITRUM SMP: page tables above 4 GiB; AP startup skipped.", 10, 0
msg_ap_timeout:
    db "BLITRUM SMP: AP startup timed out; further starts stopped.", 10, 0