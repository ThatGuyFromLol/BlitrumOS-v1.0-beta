bits 64

section .data

ac97_available:
    db 0
ac97_pci_device:
    db 0
ac97_nam_base:
    dw 0
ac97_nabm_base:
    dw 0

align 16
ac97_sine_table:
    db 0, 25, 49, 71, 90, 106, 117, 126
    db 127, 126, 117, 106, 90, 71, 49, 25
    db 0, -25, -49, -71, -90, -106, -117, -126
    db -127, -126, -117, -106, -90, -71, -49, -25

section .bss

align 8
ac97_bdl:
    resb 32

align 16
ac97_pcm_buffer:
    resb 96000

section .text

global ac97_init
global ac97_play_tone
global ac97_stop
global ac97_is_playing

extern pci_read_config_dword

AC97_PCI_CONFIG_ADDRESS equ 0x0CF8
AC97_PCI_CONFIG_DATA    equ 0x0CFC
AC97_SAMPLE_RATE        equ 48000
AC97_TONE_FRAMES        equ 24000
AC97_BDL_ENTRIES        equ 4
AC97_PO_BDBAR           equ 0x10
AC97_PO_CIV             equ 0x14
AC97_PO_LVI             equ 0x15
AC97_PO_SR              equ 0x16
AC97_PO_CR              equ 0x1B
AC97_SR_DCH             equ 0x0001
AC97_SR_CLEAR           equ 0x001C
AC97_CR_RESET           equ 0x02
AC97_CR_RUN             equ 0x01

ac97_init:
    push rbx

    mov byte [rel ac97_available], 0
    mov word [rel ac97_nam_base], 0
    mov word [rel ac97_nabm_base], 0

    xor ebx, ebx
    xor ecx, ecx

.scan_device:
    mov cl, 0x00
    call pci_read_config_dword
    cmp ax, 0xFFFF
    je .next_device

    mov cl, 0x08
    call pci_read_config_dword
    shr eax, 16
    cmp ax, 0x0401
    je .found_device

.next_device:
    inc bl
    cmp bl, 32
    jb .scan_device
    jmp .not_found

.found_device:
    mov [rel ac97_pci_device], bl

    mov cl, 0x10
    call pci_read_config_dword
    test al, 1
    jz .not_found
    and eax, 0xFFFFFFFC
    test eax, 0xFFFF0000
    jnz .not_found
    mov [rel ac97_nam_base], ax

    mov cl, 0x14
    call pci_read_config_dword
    test al, 1
    jz .not_found
    and eax, 0xFFFFFFFC
    test eax, 0xFFFF0000
    jnz .not_found
    mov [rel ac97_nabm_base], ax

    movzx eax, byte [rel ac97_pci_device]
    shl eax, 11
    or eax, 0x80000004
    mov dx, AC97_PCI_CONFIG_ADDRESS
    out dx, eax
    mov dx, AC97_PCI_CONFIG_DATA
    in eax, dx
    and eax, 0x0000FFFF
    or eax, 0x00000005
    out dx, eax

    mov dx, [rel ac97_nam_base]
    xor eax, eax
    out dx, ax

    add dx, 0x02
    out dx, ax
    mov dx, [rel ac97_nam_base]
    add dx, 0x18
    out dx, ax

    mov byte [rel ac97_available], 1
    mov eax, 1
    pop rbx
    ret

.not_found:
    xor eax, eax
    pop rbx
    ret


ac97_play_tone:
    push rbx
    push rsi
    push rdi
    push r12

    cmp byte [rel ac97_available], 1
    jne .play_failed
    test ecx, ecx
    jz .play_failed
    mov r12d, ecx

    call ac97_stop

    mov eax, r12d
    shl rax, 32
    xor edx, edx
    mov ecx, AC97_SAMPLE_RATE
    div rcx
    mov r8d, eax

    lea rsi, [rel ac97_sine_table]
    lea rdi, [rel ac97_pcm_buffer]
    xor r9d, r9d
    mov r10d, AC97_TONE_FRAMES

.sample_loop:
    mov eax, r9d
    shr eax, 27
    movsx ebx, byte [rsi + rax]
    shl ebx, 7
    mov [rdi], bx
    mov [rdi + 2], bx
    add r9d, r8d
    add rdi, 4
    dec r10d
    jnz .sample_loop

    lea rax, [rel ac97_pcm_buffer]
    mov rdx, rax
    shr rdx, 32
    test edx, edx
    jnz .play_failed
    mov r12d, eax

    lea rax, [rel ac97_bdl]
    mov rdx, rax
    shr rdx, 32
    test edx, edx
    jnz .play_failed
    mov rdi, rax
    mov ecx, AC97_BDL_ENTRIES

.bdl_loop:
    mov [rdi], r12d
    mov dword [rdi + 4], (AC97_TONE_FRAMES * 2)
    add rdi, 8
    dec ecx
    jnz .bdl_loop

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_CR
    mov al, AC97_CR_RESET
    out dx, al

    lea rax, [rel ac97_bdl]
    mov r8d, eax
    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_BDBAR
    mov eax, r8d
    out dx, eax

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_SR
    mov ax, AC97_SR_CLEAR
    out dx, ax

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_LVI
    mov al, AC97_BDL_ENTRIES - 1
    out dx, al

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_CR
    mov al, AC97_CR_RUN
    out dx, al

    mov eax, 1
    jmp .play_done

.play_failed:
    xor eax, eax

.play_done:
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret


ac97_stop:
    cmp byte [rel ac97_available], 1
    jne .stop_done

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_CR
    xor eax, eax
    out dx, al

.stop_done:
    ret


ac97_is_playing:
    cmp byte [rel ac97_available], 1
    jne .not_playing

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_CR
    in al, dx
    test al, AC97_CR_RUN
    jz .not_playing

    mov dx, [rel ac97_nabm_base]
    add dx, AC97_PO_SR
    in ax, dx
    test ax, AC97_SR_DCH
    jnz .not_playing

    mov eax, 1
    ret

.not_playing:
    xor eax, eax
    ret
