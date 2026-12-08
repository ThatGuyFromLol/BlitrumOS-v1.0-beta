; ==============================================================================
; BLITRUM OS - AHCI / SATA DRIVER
; x86-64 / NASM
;
; Funkcje:
;   find_ahci_controller
;   init_ahci_controller
;   ahci_get_active_port
;   check_ahci_ports
;   ahci_read_sectors
;   ahci_write_sectors
;
; API:
;
; find_ahci_controller:
;   RAX = AHCI HBA MMIO
;   CF  = 0 znaleziono
;   CF  = 1 brak
;
; init_ahci_controller:
;   RAX = AHCI HBA MMIO
;   RAX = AHCI HBA MMIO przy sukcesie
;   RAX = 0 przy błędzie
;   CF  = 0 sukces
;   CF  = 1 błąd
;
; ahci_get_active_port:
;   RAX = wybrany numer portu SATA
;   CF  = 0 sukces
;   RAX = 0
;   CF  = 1 błąd
;
; check_ahci_ports:
;   RAX = bitmapa wykrytych portów ATA
;   CF  = 0 sukces
;   CF  = 1 brak HBA
;
; ahci_read_sectors:
;   RCX = numer portu SATA
;   RDX = LBA 48-bit
;   R8  = liczba sektorów
;   R9  = adres bufora
;
;   RAX = 1 sukces
;   RAX = 0 błąd
;   CF  = 0 sukces
;   CF  = 1 błąd
;
; ahci_write_sectors:
;   RCX = numer portu SATA
;   RDX = LBA 48-bit
;   R8  = liczba sektorów
;   R9  = adres bufora źródłowego
;   RAX = 1 sukces
;   RAX = 0 błąd
;   CF  = 0 sukces
;   CF  = 1 błąd
;
; WAŻNE:
;
;   Po init_ahci_controller numer aktywnego portu przechowywany jest
;   w ahci_port_index.
;
;   Kernel/VFS powinien pobierać port przez ahci_get_active_port().
;
;   check_ahci_ports() pozostaje funkcją diagnostyczną oraz bazą
;   pod przyszły hot-plug / AHS-TUS.
;
; ==============================================================================

bits 64


; ==============================================================================
; AHCI / PCI CONSTANTS
; ==============================================================================

AHCI_CLASS        equ 0x01
AHCI_SUBCLASS     equ 0x06
AHCI_PROGIF       equ 0x01

PCI_BAR5          equ 0x24
PCI_BAR6          equ 0x28


; ==============================================================================
; HBA REGISTERS
; ==============================================================================

HBA_CAP           equ 0x00
HBA_GHC           equ 0x04
HBA_IS            equ 0x08
HBA_PI            equ 0x0C
HBA_VS            equ 0x10
HBA_CAP2          equ 0x24


; ==============================================================================
; PORT REGISTERS
; ==============================================================================

PXCLB             equ 0x00
PXCLBU            equ 0x04

PXFB              equ 0x08
PXFBU             equ 0x0C

PXIS              equ 0x10
PXIE              equ 0x14

PXCMD             equ 0x18

PXTFD             equ 0x20
PXSIG             equ 0x24
PXSSTS            equ 0x28
PXSCTL            equ 0x2C
PXSERR            equ 0x30
PXSAct            equ 0x34
PXCI              equ 0x38


; ==============================================================================
; PxCMD
; ==============================================================================

PXCMD_ST          equ 0x00000001
PXCMD_FRE         equ 0x00000010
PXCMD_FR          equ 0x00004000
PXCMD_CR          equ 0x00008000


; ==============================================================================
; PxIS ERROR FLAGS
; ==============================================================================

PXIS_TFES         equ 0x40000000
PXIS_HBFS         equ 0x20000000
PXIS_HBDS         equ 0x10000000
PXIS_IFS          equ 0x08000000
PXIS_INFS         equ 0x04000000
PXIS_OFS          equ 0x01000000

AHCI_ERROR_MASK   equ PXIS_TFES | PXIS_HBFS | PXIS_HBDS | PXIS_IFS | PXIS_INFS | PXIS_OFS


; ==============================================================================
; PxTFD
; ==============================================================================

ATA_STATUS_BSY    equ 0x80
ATA_STATUS_DRQ    equ 0x08
ATA_STATUS_ERR    equ 0x01


; ==============================================================================
; SATA SIGNATURES
; ==============================================================================

SATA_SIG_ATA      equ 0x00000101
SATA_SIG_ATAPI    equ 0xEB140101
SATA_SIG_SEMB     equ 0xC33C0101
SATA_SIG_PM       equ 0x96690101


; ==============================================================================
; ATA COMMAND
; ==============================================================================

ATA_READ_DMA_EXT  equ 0x25
ATA_WRITE_DMA_EXT equ 0x35


; ==============================================================================
; COMMAND SLOTS
; ==============================================================================

AHCI_MAX_SLOTS           equ 32
AHCI_COMMAND_HEADER_SIZE equ 32


; ==============================================================================
; PRDT
; ==============================================================================

PRDT_ENTRY_SIZE   equ 16
PRDT_MAX_ENTRIES  equ 16
PRDT_MAX_BYTES    equ 0x00400000


; ==============================================================================
; COMMAND TABLE
; ==============================================================================

COMMAND_TABLE_SIZE equ 512


; ==============================================================================
; TIMEOUT
; ==============================================================================

AHCI_TIMEOUT      equ 10000000


; ==============================================================================
; GLOBAL STATE
; ==============================================================================

section .bss

align 8

; Adres bazowy HBA MMIO.
ahci_base_mmio:
    resq 1

; Numer portu SATA wybranego podczas init.
;
; TO JEST GŁÓWNE ŹRÓDŁO PRAWDY DLA AKTYWNEGO PORTU.
ahci_port_index:
    resq 1

; Adres MMIO wybranego portu.
ahci_port_mmio:
    resq 1

; 1 = AHCI poprawnie zainicjalizowane.
; 0 = brak poprawnej inicjalizacji.
ahci_initialized:
    resb 1

align 4

; Liczba command slotów obsługiwanych przez HBA.
ahci_command_slots:
    resd 1

; Software bitmap zajętych slotów.
;
; bit N = 1:
;   slot N jest używany przez software.
ahci_slot_bitmap:
    resd 1


; ==============================================================================
; AHCI COMMAND LIST
;
; 32 sloty * 32 bajty = 1024 bajty.
; ==============================================================================

align 1024

ahci_command_list:
    resb 1024


; ==============================================================================
; AHCI RECEIVED FIS
; ==============================================================================

align 256

ahci_received_fis:
    resb 256


; ==============================================================================
; COMMAND TABLES
;
; 32 * 512 = 16384 bajtów.
; ==============================================================================

align 128

ahci_command_tables:
    resb AHCI_MAX_SLOTS * COMMAND_TABLE_SIZE


; ==============================================================================
; TEXT
; ==============================================================================

section .text

global find_ahci_controller
global init_ahci_controller
global ahci_get_active_port
global check_ahci_ports
global ahci_read_sectors
global ahci_write_sectors

extern pci_read_config_dword


; ==============================================================================
; FIND AHCI CONTROLLER
;
; Skan:
;   Bus      0..255
;   Device   0..31
;   Function 0..7
;
; PCI CONFIG:
;   BH = bus
;   BL = device
;   CH = function
;   CL = offset
;
; Wyjście:
;   RAX = AHCI HBA MMIO
;   CF  = 0 znaleziono
;   CF  = 1 brak
;
; Obsługiwane:
;   32-bit BAR5
;   64-bit BAR5 + BAR6
;
; ==============================================================================

find_ahci_controller:

    push rbx
    push r12
    push r13
    push r14
    push r15

    xor r12d, r12d


.bus_loop:

    xor r13d, r13d


.device_loop:

    xor r14d, r14d


.function_loop:

    ; ==========================================================================
    ; PCI VENDOR / DEVICE
    ; ==========================================================================

    mov ebx, r12d

    mov bh, bl
    mov bl, r13b

    mov ecx, r14d

    mov ch, cl
    mov cl, 0x00

    call pci_read_config_dword

    cmp ax, 0xFFFF

    je .next_function


    ; ==========================================================================
    ; PCI CLASS / SUBCLASS / PROGIF
    ; ==========================================================================

    mov ebx, r12d

    mov bh, bl
    mov bl, r13b

    mov ecx, r14d

    mov ch, cl
    mov cl, 0x08

    call pci_read_config_dword

    mov edx, eax

    shr edx, 8

    and edx, 0x00FFFFFF

    cmp edx, 0x00010601

    jne .next_function


    ; ==========================================================================
    ; READ BAR5
    ; ==========================================================================

    mov ebx, r12d

    mov bh, bl
    mov bl, r13b

    mov ecx, r14d

    mov ch, cl
    mov cl, PCI_BAR5

    call pci_read_config_dword

    mov r15d, eax


    ; ==========================================================================
    ; BAR MUST BE MEMORY
    ; ==========================================================================

    test r15d, 1

    jnz .next_function


    ; ==========================================================================
    ; BAR TYPE
    ;
    ; bits 2:1:
    ;
    ;   00 = 32-bit
    ;   10 = 64-bit
    ; ==========================================================================

    mov edx, r15d

    shr edx, 1

    and edx, 3

    cmp edx, 2

    je .bar64


    ; ==========================================================================
    ; 32-BIT BAR
    ; ==========================================================================

.bar32:

    and r15d, 0xFFFFFFF0

    test r15d, r15d

    jz .next_function

    mov eax, r15d

    mov [rel ahci_base_mmio], rax

    jmp .controller_found


    ; ==========================================================================
    ; 64-BIT BAR
    ; ==========================================================================

.bar64:

    mov ebx, r12d

    mov bh, bl
    mov bl, r13b

    mov ecx, r14d

    mov ch, cl
    mov cl, PCI_BAR6

    call pci_read_config_dword

    mov rdx, rax

    and r15d, 0xFFFFFFF0

    shl rdx, 32

    mov eax, r15d

    or rax, rdx

    test rax, rax

    jz .next_function

    mov [rel ahci_base_mmio], rax


.controller_found:

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    mov rax, [rel ahci_base_mmio]

    clc
    ret


.next_function:

    inc r14d

    cmp r14d, 8

    jb .function_loop

    inc r13d

    cmp r13d, 32

    jb .device_loop

    inc r12d

    cmp r12d, 256

    jb .bus_loop


    ; ==========================================================================
    ; NOT FOUND
    ; ==========================================================================

    mov qword [rel ahci_base_mmio], 0

    mov qword [rel ahci_port_index], 0

    mov qword [rel ahci_port_mmio], 0

    mov byte [rel ahci_initialized], 0

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    xor eax, eax

    stc
    ret


; ==============================================================================
; INIT AHCI CONTROLLER
;
; Wejście:
;   RAX = HBA MMIO
;
; Wyjście:
;   RAX = HBA MMIO przy sukcesie
;   RAX = 0 przy błędzie
;   CF  = 0 sukces
;   CF  = 1 błąd
;
; Podczas inicjalizacji wybierany jest pierwszy działający port ATA.
;
; Wybrany port jest zapisywany:
;
;   ahci_port_index
;   ahci_port_mmio
;
; Od tego momentu Kernel/VFS powinien korzystać z:
;
;   ahci_get_active_port
;
; zamiast ponownie skanować porty.
;
; ==============================================================================

init_ahci_controller:

    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    test rax, rax

    jz .init_error

    mov [rel ahci_base_mmio], rax

    mov byte [rel ahci_initialized], 0

    mov qword [rel ahci_port_index], 0

    mov qword [rel ahci_port_mmio], 0

    mov dword [rel ahci_slot_bitmap], 0

    mov dword [rel ahci_command_slots], 1


    ; ==========================================================================
    ; READ SUPPORTED COMMAND SLOT COUNT
    ; ==========================================================================

    mov edx, [rax + HBA_CAP]

    mov ecx, edx

    shr ecx, 8

    and ecx, 0x1F

    inc ecx

    cmp ecx, AHCI_MAX_SLOTS

    jbe .slots_count_valid

    mov ecx, AHCI_MAX_SLOTS


.slots_count_valid:

    mov [rel ahci_command_slots], ecx


    ; ==========================================================================
    ; ENABLE AHCI
    ; ==========================================================================

    mov edx, [rax + HBA_GHC]

    or edx, 0x80000000

    mov [rax + HBA_GHC], edx


    ; ==========================================================================
    ; PORTS IMPLEMENTED
    ; ==========================================================================

    mov edx, [rax + HBA_PI]

    test edx, edx

    jz .init_error

    xor r12d, r12d


.find_port:

    cmp r12d, 32

    jae .init_error

    mov ecx, r12d

    mov edx, [rax + HBA_PI]

    bt edx, ecx

    jnc .next_port


    ; ==========================================================================
    ; PORT MMIO
    ; ==========================================================================

    mov r13, r12

    shl r13, 7

    add r13, rax

    add r13, 0x100


    ; ==========================================================================
    ; DEVICE DETECT
    ; ==========================================================================

    mov edx, [r13 + PXSSTS]

    and edx, 0x0F

    cmp edx, 0x03

    jne .next_port


    ; ==========================================================================
    ; SATA ATA SIGNATURE
    ; ==========================================================================

    mov edx, [r13 + PXSIG]

    cmp edx, SATA_SIG_ATA

    je .ata_device


.next_port:

    inc r12d

    jmp .find_port


.ata_device:

    ; ==========================================================================
    ; ZAPISUJEMY WYBRANY PORT
    ;
    ; To jest jedyne miejsce podczas normalnej inicjalizacji,
    ; które wybiera aktywny port.
    ; ==========================================================================

    mov [rel ahci_port_mmio], r13

    mov [rel ahci_port_index], r12


    ; ==========================================================================
    ; STOP COMMAND ENGINE
    ; ==========================================================================

    and dword [r13 + PXCMD], ~(PXCMD_ST)


    ; ==========================================================================
    ; WAIT COMMAND LIST RUNNING = 0
    ; ==========================================================================

    mov ecx, AHCI_TIMEOUT


.wait_cr_clear:

    test dword [r13 + PXCMD], PXCMD_CR

    jz .cr_clear

    pause

    dec ecx

    jnz .wait_cr_clear

    jmp .init_error


.cr_clear:

    ; ==========================================================================
    ; STOP FIS RECEIVE
    ; ==========================================================================

    and dword [r13 + PXCMD], ~(PXCMD_FRE)


    ; ==========================================================================
    ; WAIT FIS RECEIVE = 0
    ; ==========================================================================

    mov ecx, AHCI_TIMEOUT


.wait_fr_clear:

    test dword [r13 + PXCMD], PXCMD_FR

    jz .fr_clear

    pause

    dec ecx

    jnz .wait_fr_clear

    jmp .init_error


.fr_clear:

    ; ==========================================================================
    ; CLEAR ERRORS
    ; ==========================================================================

    mov dword [r13 + PXSERR], 0xFFFFFFFF

    mov dword [r13 + PXIS], 0xFFFFFFFF


    ; ==========================================================================
    ; COMMAND LIST
    ; ==========================================================================

    lea rax, [rel ahci_command_list]

    mov dword [r13 + PXCLB], eax

    shr rax, 32

    mov dword [r13 + PXCLBU], eax


    ; ==========================================================================
    ; RECEIVED FIS
    ; ==========================================================================

    lea rax, [rel ahci_received_fis]

    mov dword [r13 + PXFB], eax

    shr rax, 32

    mov dword [r13 + PXFBU], eax


    ; ==========================================================================
    ; CLEAR COMMAND LIST
    ; ==========================================================================

    lea rdi, [rel ahci_command_list]

    xor eax, eax

    mov ecx, 128

    rep stosq


    ; ==========================================================================
    ; CLEAR RECEIVED FIS
    ; ==========================================================================

    lea rdi, [rel ahci_received_fis]

    xor eax, eax

    mov ecx, 32

    rep stosq


    ; ==========================================================================
    ; CLEAR COMMAND TABLES
    ; ==========================================================================

    lea rdi, [rel ahci_command_tables]

    xor eax, eax

    mov ecx, (AHCI_MAX_SLOTS * COMMAND_TABLE_SIZE) / 8

    rep stosq


    ; ==========================================================================
    ; INITIALIZE COMMAND HEADERS
    ; ==========================================================================

    xor r12d, r12d


.init_header_loop:

    cmp r12d, AHCI_MAX_SLOTS

    jae .headers_done

    mov rax, r12

    shl rax, 5

    lea rdi, [rel ahci_command_list]

    add rdi, rax

    mov rax, r12

    shl rax, 9

    lea rdx, [rel ahci_command_tables]

    add rdx, rax

    mov dword [rdi + 0], 0x00000005

    mov dword [rdi + 4], 0

    mov dword [rdi + 8], edx

    shr rdx, 32

    mov dword [rdi + 12], edx

    inc r12d

    jmp .init_header_loop


.headers_done:

    ; ==========================================================================
    ; ENABLE FIS RECEIVE
    ; ==========================================================================

    or dword [r13 + PXCMD], PXCMD_FRE


    ; ==========================================================================
    ; ENABLE COMMAND ENGINE
    ; ==========================================================================

    or dword [r13 + PXCMD], PXCMD_ST


    ; ==========================================================================
    ; READY
    ; ==========================================================================

    mov byte [rel ahci_initialized], 1

    mov rax, [rel ahci_base_mmio]

    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx

    clc
    ret


.init_error:

    mov byte [rel ahci_initialized], 0

    mov qword [rel ahci_port_index], 0

    mov qword [rel ahci_port_mmio], 0

    mov dword [rel ahci_slot_bitmap], 0

    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx

    xor eax, eax

    stc
    ret


; ==============================================================================
; GET ACTIVE AHCI PORT
;
; To jest główne API dla Kernel/VFS.
;
; Nie wykonuje żadnego ponownego skanowania PCI ani HBA.
;
; Zwraca dokładnie port wybrany przez init_ahci_controller.
;
; Wyjście:
;   RAX = numer aktywnego portu
;   CF  = 0 sukces
;
;   RAX = 0
;   CF  = 1 błąd
;
; ==============================================================================

ahci_get_active_port:

    cmp byte [rel ahci_initialized], 1

    jne .error

    mov rax, [rel ahci_port_index]

    cmp rax, 31

    ja .error

    clc
    ret


.error:

    xor eax, eax

    stc
    ret


; ==============================================================================
; CHECK AHCI PORTS
;
; FUNKCJA DIAGNOSTYCZNA.
;
; Nie służy już do wyboru portu dla VFS.
;
; Zwraca bitmapę wszystkich obecnie wykrytych portów ATA.
;
; To API zostawiamy pod:
;
;   - diagnostykę
;   - hot-plug
;   - AHS-TUS
;
; Wyjście:
;   RAX = bitmapa portów ATA
;   CF  = 0
;
;   RAX = 0
;   CF  = 1 jeżeli HBA nie istnieje
;
; ==============================================================================

check_ahci_ports:

    push rbx
    push rcx
    push rdx
    push r12
    push rsi

    mov rbx, [rel ahci_base_mmio]

    test rbx, rbx

    jz .no_ports

    mov edx, [rbx + HBA_PI]

    xor eax, eax

    xor r12d, r12d


.port_loop:

    test edx, 1

    jz .next_port

    mov rcx, r12

    shl rcx, 7

    add rcx, rbx

    add rcx, 0x100

    mov esi, [rcx + PXSSTS]

    and esi, 0x0F

    cmp esi, 0x03

    jne .next_port

    mov esi, [rcx + PXSIG]

    cmp esi, SATA_SIG_ATA

    jne .next_port

    bts rax, r12


.next_port:

    shr edx, 1

    inc r12d

    cmp r12d, 32

    jb .port_loop

    pop rsi
    pop r12
    pop rdx
    pop rcx
    pop rbx

    clc
    ret


.no_ports:

    xor eax, eax

    pop rsi
    pop r12
    pop rdx
    pop rcx
    pop rbx

    stc
    ret


; ==============================================================================
; AHCI READ SECTORS
;
; Wejście:
;
;   RCX = SATA port
;   RDX = LBA 48-bit
;   R8  = liczba sektorów
;   R9  = bufor
;
; ==============================================================================

ahci_read_sectors:
    xor r10d, r10d
    jmp ahci_transfer_sectors


ahci_write_sectors:
    mov r10d, 1


ahci_transfer_sectors:

    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15


    ; ==========================================================================
    ; CHECK INITIALIZATION
    ; ==========================================================================

    cmp byte [rel ahci_initialized], 1

    jne .read_error


    ; ==========================================================================
    ; SAVE PARAMETERS
    ; ==========================================================================

    mov r12, rcx                    ; port
    mov r13, rdx                    ; LBA
    mov r14, r8                     ; sectors
    mov r15, r9                     ; buffer


    ; ==========================================================================
    ; VALIDATION
    ; ==========================================================================

    test r14, r14

    jz .read_error

    test r15, r15

    jz .read_error

    cmp r14, 65535

    ja .read_error


    ; ==========================================================================
    ; LBA 48-BIT
    ; ==========================================================================

    mov rax, r13

    shr rax, 48

    test rax, rax

    jnz .read_error


    ; ==========================================================================
    ; PORT RANGE
    ; ==========================================================================

    cmp r12, 31

    ja .read_error


    ; ==========================================================================
    ; HBA MMIO
    ; ==========================================================================

    mov rax, [rel ahci_base_mmio]

    test rax, rax

    jz .read_error


    ; ==========================================================================
    ; PORT MMIO
    ; ==========================================================================

    mov rbx, r12

    shl rbx, 7

    add rbx, rax

    add rbx, 0x100


    ; ==========================================================================
    ; SATA DEVICE CHECK
    ; ==========================================================================

    mov eax, [rbx + PXSSTS]

    and eax, 0x0F

    cmp eax, 0x03

    jne .read_error

    mov eax, [rbx + PXSIG]

    cmp eax, SATA_SIG_ATA

    jne .read_error


    ; ==========================================================================
    ; COMMAND ENGINE
    ; ==========================================================================

    mov eax, [rbx + PXCMD]

    test eax, PXCMD_ST

    jnz .engine_running


    mov ecx, AHCI_TIMEOUT


.wait_engine_stop:

    test dword [rbx + PXCMD], PXCMD_CR

    jz .engine_stopped

    pause

    dec ecx

    jnz .wait_engine_stop

    jmp .read_error


.engine_stopped:

    or dword [rbx + PXCMD], PXCMD_FRE

    or dword [rbx + PXCMD], PXCMD_ST


.engine_running:

    ; ==========================================================================
    ; FIND FREE COMMAND SLOT
    ;
    ; R12D zostanie ponownie wykorzystane jako wybrany slot.
    ; Numer portu nie jest już potrzebny po wyliczeniu adresu portu.
    ; ==========================================================================

    mov ecx, [rel ahci_command_slots]

    test ecx, ecx

    jz .read_error

    xor r8d, r8d

    mov edx, AHCI_TIMEOUT


.find_slot:

    cmp r8d, ecx

    jae .no_slot_this_round


    lock bts dword [rel ahci_slot_bitmap], r8d

    jc .slot_locked


    ; ==========================================================================
    ; SOFTWARE LOCK zdobyty.
    ; Sprawdź sprzętowy PxCI.
    ; ==========================================================================

    mov eax, [rbx + PXCI]

    bt eax, r8d

    jc .slot_hardware_busy


    ; ==========================================================================
    ; SLOT ACQUIRED
    ; ==========================================================================

    mov r12d, r8d

    jmp .slot_acquired


.slot_hardware_busy:

    lock btr dword [rel ahci_slot_bitmap], r8d

.slot_locked:

    inc r8d

    jmp .find_slot


.no_slot_this_round:

    pause

    dec edx

    jnz .retry_slots

    jmp .read_error


.retry_slots:

    xor r8d, r8d

    jmp .find_slot


.slot_acquired:

    ; ==========================================================================
    ; COMMAND HEADER
    ; ==========================================================================

    mov rax, r12

    shl rax, 5

    lea rdi, [rel ahci_command_list]

    add rdi, rax


    ; ==========================================================================
    ; COMMAND TABLE
    ; ==========================================================================

    mov rax, r12

    shl rax, 9

    lea rsi, [rel ahci_command_tables]

    add rsi, rax


    ; ==========================================================================
    ; CLEAR COMMAND TABLE
    ; ==========================================================================

    mov rdi, rsi

    xor eax, eax

    mov ecx, COMMAND_TABLE_SIZE / 8

    rep stosq


    ; ==========================================================================
    ; HOST TO DEVICE FIS
    ; ==========================================================================

    mov byte [rsi + 0x00], 0x27
    mov byte [rsi + 0x01], 0x80
    test r10d, r10d
    jz .read_dma_command
    mov byte [rsi + 0x02], ATA_WRITE_DMA_EXT
    jmp .dma_command_ready
.read_dma_command:
    mov byte [rsi + 0x02], ATA_READ_DMA_EXT
.dma_command_ready:
    mov byte [rsi + 0x03], 0x00


    ; ==========================================================================
    ; LBA 0..23
    ; ==========================================================================

    mov rax, r13

    mov byte [rsi + 0x04], al

    shr rax, 8

    mov byte [rsi + 0x05], al

    shr rax, 8

    mov byte [rsi + 0x06], al


    ; ==========================================================================
    ; DEVICE
    ; ==========================================================================

    mov byte [rsi + 0x07], 0x40


    ; ==========================================================================
    ; LBA 24..47
    ; ==========================================================================

    shr rax, 8

    mov byte [rsi + 0x08], al

    shr rax, 8

    mov byte [rsi + 0x09], al

    shr rax, 8

    mov byte [rsi + 0x0A], al


    ; ==========================================================================
    ; FEATURES HIGH
    ; ==========================================================================

    mov byte [rsi + 0x0B], 0


    ; ==========================================================================
    ; SECTOR COUNT
    ; ==========================================================================

    mov rax, r14

    mov byte [rsi + 0x0C], al

    shr rax, 8

    mov byte [rsi + 0x0D], al


    ; ==========================================================================
    ; BUILD PRDT
    ;
    ; R15 = buffer
    ; R14 = total sectors
    ; R13 = LBA
    ; R12D = selected command slot
    ; ==========================================================================

    lea rdi, [rsi + 0x80]

    mov rsi, r15

    mov rdx, r14

    xor ecx, ecx


.prdt_loop:

    test rdx, rdx

    jz .prdt_done


    ; ==========================================================================
    ; CHECK ENTRY COUNT
    ; ==========================================================================

    cmp ecx, PRDT_MAX_ENTRIES

    jae .command_error


    ; ==========================================================================
    ; REMAINING BYTES
    ; ==========================================================================

    mov rax, rdx

    shl rax, 9

    jc .command_error


    ; ==========================================================================
    ; MAX 4 MiB
    ; ==========================================================================

    cmp rax, PRDT_MAX_BYTES

    jbe .remaining_under_4m

    mov rax, PRDT_MAX_BYTES


.remaining_under_4m:

    ; ==========================================================================
    ; BYTES TO 4 MiB BOUNDARY
    ; ==========================================================================

    mov r8, rsi

    and r8, 0x003FFFFF

    mov r9, PRDT_MAX_BYTES

    sub r9, r8


    ; ==========================================================================
    ; SELECT SMALLER
    ; ==========================================================================

    cmp rax, r9

    jbe .boundary_selected

    mov rax, r9


.boundary_selected:

    ; ==========================================================================
    ; WHOLE SECTORS ONLY
    ; ==========================================================================

    test rax, 0x1FF

    jz .sector_aligned

    and rax, ~0x1FF


.sector_aligned:

    test rax, rax

    jz .command_error


    ; ==========================================================================
    ; SECTORS IN ENTRY
    ; ==========================================================================

    mov r8, rax

    shr r8, 9

    test r8, r8

    jz .command_error


    ; ==========================================================================
    ; DBC = BYTES - 1
    ; ==========================================================================

    mov r9, rax

    dec r9


    ; ==========================================================================
    ; IOC ONLY ON LAST ENTRY
    ; ==========================================================================

    cmp r8, rdx

    jne .not_last_prdt

    or r9d, 0x80000000


.not_last_prdt:

    ; ==========================================================================
    ; DATA BASE ADDRESS LOW
    ; ==========================================================================

    mov rax, rsi

    mov [rdi + 0x00], eax


    ; ==========================================================================
    ; DATA BASE ADDRESS HIGH
    ; ==========================================================================

    shr rax, 32

    mov [rdi + 0x04], eax


    ; ==========================================================================
    ; RESERVED
    ; ==========================================================================

    mov dword [rdi + 0x08], 0


    ; ==========================================================================
    ; DBC / IOC
    ; ==========================================================================

    mov [rdi + 0x0C], r9d


    ; ==========================================================================
    ; ADVANCE BUFFER
    ; ==========================================================================

    mov rax, r8

    shl rax, 9

    add rsi, rax

    jc .command_error


    ; ==========================================================================
    ; ADVANCE LBA
    ; ==========================================================================

    add r13, r8

    jc .command_error


    ; ==========================================================================
    ; REMAINING SECTORS
    ; ==========================================================================

    sub rdx, r8


    ; ==========================================================================
    ; NEXT PRDT
    ; ==========================================================================

    add rdi, PRDT_ENTRY_SIZE

    inc ecx

    jmp .prdt_loop


.prdt_done:

    ; ==========================================================================
    ; COMMAND HEADER
    ;
    ; bits 0..4   = CFL = 5
    ; bits 16..31 = PRDTL
    ; ==========================================================================

    mov rax, r12

    shl rax, 5

    lea rdi, [rel ahci_command_list]

    add rdi, rax

    mov eax, ecx

    shl eax, 16

    or eax, 0x00000005
    test r10d, r10d
    jz .command_header_ready
    or eax, 0x00000040
.command_header_ready:

    mov [rdi + 0], eax


    ; ==========================================================================
    ; CLEAR PORT STATUS
    ; ==========================================================================

    mov dword [rbx + PXIS], 0xFFFFFFFF

    mov dword [rbx + PXSERR], 0xFFFFFFFF


    ; ==========================================================================
    ; ISSUE COMMAND
    ; ==========================================================================

    mov eax, 1

    mov ecx, r12d

    shl eax, cl

    or dword [rbx + PXCI], eax


    ; ==========================================================================
    ; WAIT COMMAND
    ; ==========================================================================

    mov ecx, AHCI_TIMEOUT


.wait_command:

    ; ==========================================================================
    ; CHECK AHCI ERRORS
    ; ==========================================================================

    mov eax, [rbx + PXIS]

    test eax, AHCI_ERROR_MASK

    jnz .read_error_clear


    ; ==========================================================================
    ; CHECK COMMAND COMPLETION
    ; ==========================================================================

    mov eax, [rbx + PXCI]

    mov edx, r12d

    bt eax, edx

    jnc .command_complete


    pause

    dec ecx

    jnz .wait_command

    ; Timeout.
    ;
    ; Jeżeli hardware nadal wykonuje DMA, software-lock zostaje.
    jmp .read_timeout


.command_complete:

    ; ==========================================================================
    ; ATA STATUS
    ; ==========================================================================

    mov eax, [rbx + PXTFD]

    test eax, ATA_STATUS_ERR

    jnz .read_error_clear

    test eax, ATA_STATUS_BSY

    jnz .read_error_clear


    ; ==========================================================================
    ; RELEASE SOFTWARE SLOT
    ; ==========================================================================

    lock btr dword [rel ahci_slot_bitmap], r12d


    ; ==========================================================================
    ; SUCCESS
    ; ==========================================================================

    mov eax, 1

    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx

    clc
    ret


; ==============================================================================
; COMMAND ERROR
; ==============================================================================

.command_error:

    mov eax, [rbx + PXCI]

    bt eax, r12d

    jc .read_error_hw_busy

    lock btr dword [rel ahci_slot_bitmap], r12d

    jmp .read_error


; ==============================================================================
; AHCI ERROR
; ==============================================================================

.read_error_clear:

    mov dword [rbx + PXSERR], 0xFFFFFFFF

    mov dword [rbx + PXIS], 0xFFFFFFFF

    mov eax, [rbx + PXCI]

    bt eax, r12d

    jc .read_error_hw_busy

    lock btr dword [rel ahci_slot_bitmap], r12d

    jmp .read_error


; ==============================================================================
; TIMEOUT
;
; Jeżeli PxCI nadal zawiera slot, software-lock pozostaje ustawiony.
; Dzięki temu kolejna operacja nie nadpisze command table używanej przez DMA.
;
; Późniejszy moduł recovery może bezpiecznie przejąć ten przypadek.
; ==============================================================================

.read_timeout:

    mov eax, [rbx + PXCI]

    bt eax, r12d

    jc .read_error_hw_busy

    lock btr dword [rel ahci_slot_bitmap], r12d

    jmp .read_error


.read_error_hw_busy:

    xor eax, eax

    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx

    stc
    ret


; ==============================================================================
; GENERIC READ ERROR
; ==============================================================================

.read_error:

    xor eax, eax

    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx

    stc
    ret