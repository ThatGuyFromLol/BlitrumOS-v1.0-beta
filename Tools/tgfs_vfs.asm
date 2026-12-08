; ==============================================================================
; BLITRUM OS
; TGFS + VFS
;
; x86-64 / NASM
;
; AHCI <-> VFS <-> TGFS
;
; FULL TGFS REGISTRY INTEGRITY VALIDATION
;
; ==============================================================================

bits 64


; ==============================================================================
; EXPORTS
; ==============================================================================

section .text

global vfs_mount_drive
global tgfs_validate_registry
global tgfs_find_files_by_tag
global tgfs_list_files
global tgfs_load_and_map_file
global tgfs_create_file
global tgfs_write_file
global tgfs_rename_file
global tgfs_delete_file
global syscall_compatibility_layer
global tgfs_last_file_size
global tgfs_last_file_checksum


; ==============================================================================
; EXTERNALS
; ==============================================================================

extern ahci_read_sectors
extern ahci_write_sectors

extern pmm_alloc_page
extern pmm_free_page

extern shell_print
extern hid_get_last_key


; ==============================================================================
; FILESYSTEM TYPES
; ==============================================================================

FS_TYPE_UNKNOWN           equ 0
FS_TYPE_TGFS              equ 1


; ==============================================================================
; TGFS TAGS
; ==============================================================================

TAG_SYSTEM                equ 0x00000001
TAG_GUI                   equ 0x00000002
TAG_APPLICATION           equ 0x00000004
TAG_IMAGE                 equ 0x00000008
TAG_AUDIO                 equ 0x00000010
TAG_VIDEO                 equ 0x00000020
TAG_TEXT                  equ 0x00000040

TAG_FOREIGN_ELF           equ 0x00010000
TAG_FOREIGN_EXE           equ 0x00020000


; ==============================================================================
; TGFS DISK FORMAT
; ==============================================================================

TGFS_SECTOR_SIZE          equ 512

TGFS_SUPERBLOCK_LBA       equ 1
TGFS_REGISTRY_DEFAULT_LBA equ 2
TGFS_DATA_START_LBA       equ 3

TGFS_ENTRY_SIZE           equ 64
TGFS_MAX_ENTRIES          equ 8


; ==============================================================================
; TGFS SUPERBLOCK
;
; +00  "TGFS"              4 bytes
; +04  registry LBA        8 bytes
; +12  total disk sectors  8 bytes (zero means legacy read-only volume)
;
; ==============================================================================

TGFS_SB_SIGNATURE         equ 0
TGFS_SB_REGISTRY_LBA      equ 4
TGFS_SB_DISK_SECTORS      equ 12


; ==============================================================================
; TGFS REGISTRY ENTRY
;
; +00 DWORD  file ID
; +04 DWORD  tags
; +08 16B    name
; +24 DWORD  version
; +28 DWORD  reserved
; +32 QWORD  data LBA
; +40 QWORD  file size
; +48 QWORD  checksum XOR-64
; +56 QWORD  reserved
;
; ==============================================================================

TGFS_ENTRY_ID             equ 0
TGFS_ENTRY_TAGS           equ 4
TGFS_ENTRY_NAME           equ 8
TGFS_ENTRY_VERSION        equ 24
TGFS_ENTRY_RESERVED0      equ 28
TGFS_ENTRY_LBA            equ 32
TGFS_ENTRY_SIZE_BYTES     equ 40
TGFS_ENTRY_CHECKSUM       equ 48
TGFS_ENTRY_RESERVED1      equ 56


; ==============================================================================
; FILE SIZE LIMITS
; ==============================================================================

TGFS_MIN_FILE_SIZE        equ 1
TGFS_MAX_FILE_SIZE        equ 0x00200000


; ==============================================================================
; SAFE LOAD AREA
;
; 64 MiB .. 96 MiB
; ==============================================================================

TGFS_LOAD_MIN             equ 0x04000000
TGFS_LOAD_MAX             equ 0x06000000


; ==============================================================================
; ELF64
; ==============================================================================

ELF_MAGIC                 equ 0x464C457F

ELF_CLASS_64              equ 2
ELF_DATA_LSB              equ 1
ELF_MACHINE_X86_64        equ 0x003E

ELF_TYPE_EXEC             equ 2
ELF_TYPE_DYN              equ 3

ELF_HEADER_SIZE            equ 64
ELF_PHDR_SIZE              equ 56


; ==============================================================================
; PE32+
; ==============================================================================

PE_DOS_MAGIC              equ 0x5A4D
PE_SIGNATURE              equ 0x00004550
PE64_OPTIONAL_MAGIC       equ 0x020B


; ==============================================================================
; INTERNAL STATE
; ==============================================================================

section .data

align 8

current_fs_type:
    db FS_TYPE_UNKNOWN


align 8

tgfs_registry_lba:
    dq TGFS_REGISTRY_DEFAULT_LBA

align 8
tgfs_disk_sectors:
    dq 0


align 8

tgfs_last_file_size:
    dq 0


align 8

tgfs_last_file_checksum:
    dq 0


; ==============================================================================
; VFS MOUNT DRIVE
;
; INPUT:
;   RCX = SATA port
;
; OUTPUT:
;   RAX = FS_TYPE_TGFS
;   RAX = 0 on failure
;
; ==============================================================================

section .text

vfs_mount_drive:

    push rbx
    push r12
    push r13

    mov r12, rcx
    mov qword [rel tgfs_disk_sectors], 0

    ; ==========================================================================
    ; 512-byte local buffer.
    ; ==========================================================================

    sub rsp, TGFS_SECTOR_SIZE

    mov r13, rsp


    ; ==========================================================================
    ; READ TGFS SUPERBLOCK
    ; ==========================================================================

    mov rcx, r12
    mov rdx, TGFS_SUPERBLOCK_LBA
    mov r8, 1
    mov r9, r13

    call ahci_read_sectors

    jc .mount_failed


    ; ==========================================================================
    ; CHECK "TGFS"
    ; ==========================================================================

    cmp dword [r13 + TGFS_SB_SIGNATURE], 0x53464754
    jne .mount_failed


    ; ==========================================================================
    ; READ REGISTRY LBA
    ; ==========================================================================

    mov rax, [r13 + TGFS_SB_REGISTRY_LBA]

    test rax, rax
    jz .mount_failed

    ; Registry must be after the superblock.
    cmp rax, TGFS_SUPERBLOCK_LBA
    jbe .mount_failed

    ; Registry LBA itself must fit AHCI 48-bit addressing.
    mov rdx, rax
    shr rdx, 48
    test rdx, rdx
    jnz .mount_failed

    ; Registry occupies one complete sector.
    ;
    ; It may legally be LBA 2.
    ; Data starts at LBA 3.
    ;
    ; Therefore only registry LBAs >= DATA_START_LBA would collide
    ; with the data area and are rejected later by the full validator.
    mov [rel tgfs_registry_lba], rax

    mov rax, [r13 + TGFS_SB_DISK_SECTORS]
    test rax, rax
    jz .capacity_ready
    cmp rax, TGFS_DATA_START_LBA
    jb .mount_failed
    mov rdx, rax
    shr rdx, 48
    test rdx, rdx
    jnz .mount_failed
    mov [rel tgfs_disk_sectors], rax

.capacity_ready:

    ; ==========================================================================
    ; VALIDATE REGISTRY THROUGH AHCI
    ;
    ; This deliberately makes mounting a real end-to-end test:
    ;
    ;   SATA -> AHCI -> registry -> TGFS integrity
    ; ==========================================================================

    mov rcx, r12

    call tgfs_validate_registry

    jc .mount_failed


    ; ==========================================================================
    ; TGFS IS NOW REALLY MOUNTED
    ; ==========================================================================

    mov byte [rel current_fs_type], FS_TYPE_TGFS

    mov eax, FS_TYPE_TGFS


    add rsp, TGFS_SECTOR_SIZE

    pop r13
    pop r12
    pop rbx

    clc
    ret


.mount_failed:

    mov byte [rel current_fs_type], FS_TYPE_UNKNOWN

    mov qword [rel tgfs_registry_lba], TGFS_REGISTRY_DEFAULT_LBA
    mov qword [rel tgfs_disk_sectors], 0

    xor eax, eax

    add rsp, TGFS_SECTOR_SIZE

    pop r13
    pop r12
    pop rbx

    stc
    ret


; ==============================================================================
; TGFS VALIDATE REGISTRY
;
; INPUT:
;   RCX = SATA port
;
; OUTPUT:
;   RAX = 1 valid
;   RAX = 0 invalid
;   CF  = 0 valid
;   CF  = 1 invalid
;
; FULL VALIDATION:
;
;   1. registry LBA exists
;   2. registry LBA is inside AHCI 48-bit range
;   3. registry does not occupy the data area
;   4. registry sector is readable
;   5. every occupied entry has:
;        - non-zero file ID
;        - non-zero tags
;        - valid data LBA
;        - valid file size
;        - valid sector count
;        - valid 48-bit end LBA
;   6. no duplicate File IDs
;   7. no file overlaps another file
;   8. no file overlaps registry
;   9. all data starts at or after TGFS_DATA_START_LBA
;
; ==============================================================================

tgfs_validate_registry:

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rcx


    ; ==========================================================================
    ; REGISTRY LBA
    ; ==========================================================================

    mov r13, [rel tgfs_registry_lba]

    test r13, r13
    jz .registry_invalid


    ; Registry must not be sector 0 or superblock.
    cmp r13, TGFS_SUPERBLOCK_LBA
    jbe .registry_invalid


    ; Registry LBA must fit AHCI 48-bit addressing.
    mov rax, r13
    shr rax, 48
    test rax, rax
    jnz .registry_invalid


    ; ==========================================================================
    ; REGISTRY MUST NOT BE INSIDE DATA AREA
    ;
    ; Current TGFS format:
    ;
    ;   LBA 0 = MBR
    ;   LBA 1 = superblock
    ;   LBA 2 = registry
    ;   LBA 3+ = data
    ;
    ; Therefore any registry LBA >= 3 would collide with the data region.
    ; ==========================================================================

    cmp r13, TGFS_DATA_START_LBA
    jae .registry_invalid


    ; ==========================================================================
    ; STACK BUFFER
    ;
    ; 512 bytes are enough for the complete registry sector.
    ; ==========================================================================

    sub rsp, TGFS_SECTOR_SIZE

    mov r15, rsp


    ; ==========================================================================
    ; READ REGISTRY
    ; ==========================================================================

    mov rcx, r12
    mov rdx, r13
    mov r8, 1
    mov r9, r15

    call ahci_read_sectors

    jc .registry_invalid_stack


    ; ==========================================================================
    ; FIRST PASS
    ;
    ; Validate every occupied entry independently.
    ; ==========================================================================

    xor ebx, ebx


.registry_first_pass:

    cmp ebx, TGFS_MAX_ENTRIES
    jae .registry_second_pass


    ; ==========================================================================
    ; ENTRY ADDRESS
    ; ==========================================================================

    mov rax, rbx
    shl rax, 6

    lea r14, [r15 + rax]


    ; ==========================================================================
    ; FILE ID
    ;
    ; ID = 0 means unused entry.
    ; ==========================================================================

    mov eax, [r14 + TGFS_ENTRY_ID]

    test eax, eax
    jz .first_pass_next


    ; ==========================================================================
    ; TAGS
    ;
    ; A real entry must have at least one tag.
    ; ==========================================================================

    mov eax, [r14 + TGFS_ENTRY_TAGS]

    test eax, eax
    jz .registry_invalid_stack


    ; ==========================================================================
    ; DATA LBA
    ; ==========================================================================

    mov rax, [r14 + TGFS_ENTRY_LBA]

    ; Must be inside the data area.
    cmp rax, TGFS_DATA_START_LBA
    jb .registry_invalid_stack


    ; Must fit AHCI 48-bit addressing.
    mov rdx, rax
    shr rdx, 48
    test rdx, rdx
    jnz .registry_invalid_stack


    ; ==========================================================================
    ; FILE SIZE
    ; ==========================================================================

    mov rdx, [r14 + TGFS_ENTRY_SIZE_BYTES]

    cmp rdx, TGFS_MIN_FILE_SIZE
    jb .registry_invalid_stack

    cmp rdx, TGFS_MAX_FILE_SIZE
    ja .registry_invalid_stack


    ; ==========================================================================
    ; CALCULATE SECTOR COUNT
    ;
    ; sectors = ceil(size / 512)
    ; ==========================================================================

    mov rax, rdx

    add rax, TGFS_SECTOR_SIZE - 1

    jc .registry_invalid_stack

    shr rax, 9

    test rax, rax
    jz .registry_invalid_stack


    ; ==========================================================================
    ; DATA LBA + SECTOR COUNT
    ;
    ; End LBA is exclusive.
    ; ==========================================================================

    mov rcx, [r14 + TGFS_ENTRY_LBA]

    add rcx, rax

    jc .registry_invalid_stack


    ; End LBA must remain inside 48-bit AHCI range.
    mov rdx, rcx

    shr rdx, 48

    test rdx, rdx
    jnz .registry_invalid_stack

    mov rdx, [rel tgfs_disk_sectors]
    test rdx, rdx
    jz .data_end_in_capacity
    cmp rcx, rdx
    ja .registry_invalid_stack

.data_end_in_capacity:

    ; ==========================================================================
    ; DATA RANGE MUST NOT TOUCH REGISTRY
    ;
    ; Registry occupies:
    ;
    ;   [registry_lba, registry_lba + 1)
    ;
    ; Since data must start at >= 3 this should already be impossible,
    ; but we keep the explicit check so the invariant is protected here.
    ; ==========================================================================

    mov rdx, [r14 + TGFS_ENTRY_LBA]

    cmp rdx, r13
    je .registry_invalid_stack


.first_pass_next:

    inc ebx

    jmp .registry_first_pass


    ; ==========================================================================
    ; SECOND PASS
    ;
    ; Check:
    ;
    ;   - duplicate File IDs
    ;   - overlapping data ranges
    ;
    ; Only entries with ID != 0 participate.
    ; ==========================================================================

.registry_second_pass:

    xor ebx, ebx


.outer_entry_loop:

    cmp ebx, TGFS_MAX_ENTRIES
    jae .registry_valid


    ; ==========================================================================
    ; OUTER ENTRY ADDRESS
    ; ==========================================================================

    mov rax, rbx
    shl rax, 6

    lea r14, [r15 + rax]


    ; ==========================================================================
    ; UNUSED OUTER ENTRY
    ; ==========================================================================

    mov eax, [r14 + TGFS_ENTRY_ID]

    test eax, eax
    jz .outer_next


    ; ==========================================================================
    ; SAVE OUTER FILE ID
    ; ==========================================================================

    mov r12d, eax


    ; ==========================================================================
    ; OUTER RANGE
    ;
    ; r8  = start LBA
    ; r9  = end LBA (exclusive)
    ; ==========================================================================

    mov r8, [r14 + TGFS_ENTRY_LBA]

    mov rax, [r14 + TGFS_ENTRY_SIZE_BYTES]

    add rax, TGFS_SECTOR_SIZE - 1

    jc .registry_invalid_stack

    shr rax, 9

    mov r9, r8

    add r9, rax

    jc .registry_invalid_stack


    ; ==========================================================================
    ; INNER LOOP
    ;
    ; Compare only entries after the outer entry.
    ; ==========================================================================

    mov edi, ebx
    inc edi


.inner_entry_loop:

    cmp edi, TGFS_MAX_ENTRIES
    jae .outer_next


    ; ==========================================================================
    ; INNER ENTRY ADDRESS
    ; ==========================================================================

    mov rax, rdi
    shl rax, 6

    lea rsi, [r15 + rax]


    ; ==========================================================================
    ; UNUSED INNER ENTRY
    ; ==========================================================================

    mov eax, [rsi + TGFS_ENTRY_ID]

    test eax, eax
    jz .inner_next


    ; ==========================================================================
    ; DUPLICATE FILE ID CHECK
    ; ==========================================================================

    cmp eax, r12d
    je .registry_invalid_stack


    ; ==========================================================================
    ; INNER RANGE
    ;
    ; r10 = start LBA
    ; r11 = end LBA (exclusive)
    ; ==========================================================================

    mov r10, [rsi + TGFS_ENTRY_LBA]

    mov rax, [rsi + TGFS_ENTRY_SIZE_BYTES]

    add rax, TGFS_SECTOR_SIZE - 1

    jc .registry_invalid_stack

    shr rax, 9

    mov r11, r10

    add r11, rax

    jc .registry_invalid_stack


    ; ==========================================================================
    ; RANGE OVERLAP TEST
    ;
    ; Two half-open ranges:
    ;
    ;   A = [r8,  r9)
    ;   B = [r10, r11)
    ;
    ; They do NOT overlap when:
    ;
    ;   A.end <= B.start
    ; OR
    ;   B.end <= A.start
    ;
    ; Otherwise they overlap.
    ; ==========================================================================

    cmp r9, r10
    jbe .no_overlap

    cmp r11, r8
    jbe .no_overlap


    ; ==========================================================================
    ; OVERLAP DETECTED
    ; ==========================================================================

    jmp .registry_invalid_stack


.no_overlap:

.inner_next:

    inc edi

    jmp .inner_entry_loop


.outer_next:

    inc ebx

    jmp .outer_entry_loop


; ==============================================================================
; REGISTRY VALID
; ==============================================================================

.registry_valid:

    add rsp, TGFS_SECTOR_SIZE

    mov eax, 1

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    clc
    ret


; ==============================================================================
; REGISTRY INVALID
; ==============================================================================

.registry_invalid_stack:

    add rsp, TGFS_SECTOR_SIZE


.registry_invalid:

    xor eax, eax

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    stc
    ret


; ==============================================================================
; TGFS FIND FILES BY TAG
;
; INPUT:
;   RCX = SATA port
;   RDX = tag mask
;   R8  = output array
;
; OUTPUT:
;   RAX = number of matching files
;
; ==============================================================================

tgfs_find_files_by_tag:

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rcx
    mov r13, rdx
    mov r14, r8

    test r14, r14
    jz .search_failed


    sub rsp, TGFS_SECTOR_SIZE

    mov r15, rsp


    ; ==========================================================================
    ; Registry LBA
    ; ==========================================================================

    mov rdx, [rel tgfs_registry_lba]

    test rdx, rdx
    jz .search_failed_stack

    cmp rdx, TGFS_SUPERBLOCK_LBA
    jbe .search_failed_stack

    mov rax, rdx
    shr rax, 48
    test rax, rax
    jnz .search_failed_stack

    cmp rdx, TGFS_DATA_START_LBA
    jae .search_failed_stack


    ; ==========================================================================
    ; Read registry
    ; ==========================================================================

    mov rcx, r12
    mov r8, 1
    mov r9, r15

    call ahci_read_sectors

    jc .search_failed_stack


    xor ebx, ebx
    xor eax, eax


.search_loop:

    cmp ebx, TGFS_MAX_ENTRIES
    jae .search_done


    mov rdx, rbx
    shl rdx, 6

    lea rsi, [r15 + rdx]


    ; ==========================================================================
    ; FILE ID
    ; ==========================================================================

    mov edx, [rsi + TGFS_ENTRY_ID]

    test edx, edx
    jz .next_entry


    ; ==========================================================================
    ; TAGS
    ; ==========================================================================

    mov edx, [rsi + TGFS_ENTRY_TAGS]

    test edx, edx
    jz .next_entry


    ; ==========================================================================
    ; ALL REQUESTED BITS MUST EXIST
    ; ==========================================================================

    mov ecx, edx

    and ecx, r13d

    cmp ecx, r13d
    jne .next_entry


    ; ==========================================================================
    ; STORE FILE ID
    ; ==========================================================================

    mov edx, [rsi + TGFS_ENTRY_ID]

    mov [r14 + rax * 4], edx

    inc rax

    cmp rax, TGFS_MAX_ENTRIES
    jae .search_done


.next_entry:

    inc ebx

    jmp .search_loop


.search_done:

    add rsp, TGFS_SECTOR_SIZE

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    clc
    ret


.search_failed_stack:

    add rsp, TGFS_SECTOR_SIZE


.search_failed:

    xor eax, eax

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    stc
    ret


; ==============================================================================
; TGFS LIST FILES
;
; INPUT:
;   RCX = SATA port
;   RDX = output buffer for TGFS_MAX_ENTRIES * TGFS_ENTRY_SIZE bytes
;
; OUTPUT:
;   RAX = number of entries
;   CF  = 0 on success, 1 on error
;
; Entries are returned compacted in their on-disk 64-byte format.
; ==============================================================================

tgfs_list_files:

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rcx
    mov r13, rdx

    test r13, r13
    jz .list_failed

    cmp byte [rel current_fs_type], FS_TYPE_TGFS
    jne .list_failed

    sub rsp, TGFS_SECTOR_SIZE
    mov r15, rsp

    mov rcx, r12
    mov rdx, [rel tgfs_registry_lba]
    mov r8, 1
    mov r9, r15
    call ahci_read_sectors

    jc .list_failed_stack

    xor ebx, ebx
    xor r14d, r14d

.list_entry:
    cmp ebx, TGFS_MAX_ENTRIES
    jae .list_done

    mov rax, rbx
    shl rax, 6
    lea rsi, [r15 + rax]

    cmp dword [rsi + TGFS_ENTRY_ID], 0
    je .list_next

    mov rdi, r14
    shl rdi, 6
    add rdi, r13
    mov ecx, TGFS_ENTRY_SIZE / 8
    rep movsq

    inc r14d

.list_next:
    inc ebx
    jmp .list_entry

.list_done:
    add rsp, TGFS_SECTOR_SIZE
    mov eax, r14d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    clc
    ret

.list_failed_stack:
    add rsp, TGFS_SECTOR_SIZE

.list_failed:
    mov rax, -1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    stc
    ret


; ============================================================================
; TGFS FILE MUTATION HELPERS
; ============================================================================

tgfs_validate_name:
    test rcx, rcx
    jz .name_invalid

    mov rsi, rcx
    xor eax, eax

.name_loop:
    movzx edx, byte [rsi + rax]
    test dl, dl
    jz .name_done

    cmp eax, 15
    jae .name_invalid
    cmp dl, 0x20
    jb .name_invalid
    cmp dl, 0x7E
    ja .name_invalid
    cmp dl, '/'
    je .name_invalid
    cmp dl, 0x5C
    je .name_invalid

    inc eax
    jmp .name_loop

.name_done:
    test eax, eax
    jz .name_invalid
    ret

.name_invalid:
    xor eax, eax
    ret


tgfs_read_registry_sector:
    mov r9, rdx
    mov rdx, [rel tgfs_registry_lba]
    mov r8d, 1
    jmp ahci_read_sectors


tgfs_write_registry_sector:
    mov r9, rdx
    mov rdx, [rel tgfs_registry_lba]
    mov r8d, 1
    jmp ahci_write_sectors


; INPUT:
;   RCX = SATA port
;   RDX = NUL-terminated name (1..15 printable ASCII bytes)
;   R8  = file data
;   R9  = file size
;   R10D = file tags
; OUTPUT:
;   RAX = new file ID, CF=0 on success; RAX=0, CF=1 on failure
tgfs_create_file:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1072

    mov r12, rcx
    mov r13, rdx
    mov r14, r8
    mov r15, r9
    mov ebx, r10d

    cmp byte [rel current_fs_type], FS_TYPE_TGFS
    jne .create_failed
    cmp qword [rel tgfs_disk_sectors], TGFS_DATA_START_LBA
    jb .create_failed
    test r14, r14
    jz .create_failed
    cmp r15, TGFS_MIN_FILE_SIZE
    jb .create_failed
    cmp r15, TGFS_MAX_FILE_SIZE
    ja .create_failed

    mov rcx, r13
    call tgfs_validate_name
    test eax, eax
    jz .create_failed
    mov [rsp + 1048], eax

    mov rcx, r12
    call tgfs_validate_registry
    jc .create_failed

    mov rcx, r12
    mov rdx, rsp
    call tgfs_read_registry_sector
    jc .create_failed

    mov r10d, -1
    xor r11d, r11d
    mov r8, TGFS_DATA_START_LBA
    xor ecx, ecx

.create_scan:
    cmp ecx, TGFS_MAX_ENTRIES
    jae .create_scan_done

    mov eax, ecx
    shl rax, 6
    lea rdi, [rsp + rax]
    mov eax, [rdi + TGFS_ENTRY_ID]
    test eax, eax
    jz .create_empty_slot

    cmp eax, r11d
    jbe .create_check_end
    mov r11d, eax

.create_check_end:
    mov rax, [rdi + TGFS_ENTRY_SIZE_BYTES]
    add rax, TGFS_SECTOR_SIZE - 1
    jc .create_failed
    shr rax, 9
    add rax, [rdi + TGFS_ENTRY_LBA]
    jc .create_failed
    cmp rax, r8
    jbe .create_next_slot
    mov r8, rax
    jmp .create_next_slot

.create_empty_slot:
    cmp r10d, -1
    jne .create_next_slot
    mov r10d, ecx

.create_next_slot:
    inc ecx
    jmp .create_scan

.create_scan_done:
    cmp r10d, -1
    je .create_failed
    cmp r11d, 0xFFFFFFFF
    je .create_failed
    inc r11d
    mov [rsp + 1056], r11d

    mov rax, r15
    add rax, TGFS_SECTOR_SIZE - 1
    jc .create_failed
    shr rax, 9
    mov [rsp + 1040], rax
    mov [rsp + 1032], r8
    mov rdx, r8
    add rdx, rax
    jc .create_failed
    cmp rdx, [rel tgfs_disk_sectors]
    ja .create_failed

    mov eax, r10d
    shl rax, 6
    lea rsi, [rsp + rax]
    mov [rsp + 1024], rsi

    mov rdi, rsi
    xor eax, eax
    mov ecx, TGFS_ENTRY_SIZE / 8
    rep stosq

    mov rsi, [rsp + 1024]
    mov eax, [rsp + 1056]
    mov [rsi + TGFS_ENTRY_ID], eax
    mov [rsi + TGFS_ENTRY_TAGS], ebx
    mov dword [rsi + TGFS_ENTRY_VERSION], 1
    mov rax, [rsp + 1032]
    mov [rsi + TGFS_ENTRY_LBA], rax
    mov [rsi + TGFS_ENTRY_SIZE_BYTES], r15

    mov rsi, [rsp + 1024]
    lea rdi, [rsi + TGFS_ENTRY_NAME]
    mov rsi, r13
    mov ecx, [rsp + 1048]
    rep movsb

    mov rcx, r14
    mov rdx, r15
    call tgfs_compute_checksum
    mov rsi, [rsp + 1024]
    mov [rsi + TGFS_ENTRY_CHECKSUM], rax

    mov r8, r15
    shr r8, 9
    test r8, r8
    jz .create_last_sector

    mov rcx, r12
    mov rdx, [rsp + 1032]
    mov r9, r14
    call ahci_write_sectors
    jc .create_failed

.create_last_sector:
    mov eax, r15d
    and eax, TGFS_SECTOR_SIZE - 1
    test eax, eax
    jz .create_commit_registry
    mov [rsp + 1052], eax

    lea rdi, [rsp + TGFS_SECTOR_SIZE]
    xor eax, eax
    mov ecx, TGFS_SECTOR_SIZE / 8
    rep stosq

    mov rsi, r14
    mov rax, r15
    and rax, ~(TGFS_SECTOR_SIZE - 1)
    add rsi, rax
    lea rdi, [rsp + TGFS_SECTOR_SIZE]
    mov ecx, [rsp + 1052]
    rep movsb

    mov rcx, r12
    mov rdx, [rsp + 1032]
    mov rax, r15
    shr rax, 9
    add rdx, rax
    mov r8d, 1
    lea r9, [rsp + TGFS_SECTOR_SIZE]
    call ahci_write_sectors
    jc .create_failed

.create_commit_registry:
    mov rcx, r12
    mov rdx, rsp
    call tgfs_write_registry_sector
    jc .create_failed

    mov eax, [rsp + 1056]
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    clc
    ret

.create_failed:
    xor eax, eax
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    stc
    ret


; INPUT:
;   RCX = SATA port
;   RDX = file ID
;   R8  = file data
;   R9  = file size
; OUTPUT:
;   RAX = 1 on success; RAX = 0 on failure; CF indicates status
;
; New data is written to unused sectors before the registry is committed, so
; a failed write leaves the previous file entry intact.
tgfs_write_file:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1072

    mov r12, rcx
    mov r13d, edx
    mov r14, r8
    mov r15, r9

    test r13d, r13d
    jz .write_failed
    test r14, r14
    jz .write_failed
    cmp r15, TGFS_MIN_FILE_SIZE
    jb .write_failed
    cmp r15, TGFS_MAX_FILE_SIZE
    ja .write_failed
    cmp byte [rel current_fs_type], FS_TYPE_TGFS
    jne .write_failed
    cmp qword [rel tgfs_disk_sectors], TGFS_DATA_START_LBA
    jbe .write_failed

    mov rcx, r12
    call tgfs_validate_registry
    jc .write_failed

    mov rcx, r12
    mov rdx, rsp
    call tgfs_read_registry_sector
    jc .write_failed

    mov qword [rsp + 1024], 0
    mov r8, TGFS_DATA_START_LBA
    xor ecx, ecx

.write_scan:
    cmp ecx, TGFS_MAX_ENTRIES
    jae .write_scan_done

    mov eax, ecx
    shl rax, 6
    lea rdi, [rsp + rax]
    mov eax, [rdi + TGFS_ENTRY_ID]
    test eax, eax
    jz .write_next_entry

    cmp eax, r13d
    jne .write_check_end
    mov [rsp + 1024], rdi

.write_check_end:
    mov rax, [rdi + TGFS_ENTRY_SIZE_BYTES]
    add rax, TGFS_SECTOR_SIZE - 1
    jc .write_failed
    shr rax, 9
    add rax, [rdi + TGFS_ENTRY_LBA]
    jc .write_failed
    cmp rax, r8
    jbe .write_next_entry
    mov r8, rax

.write_next_entry:
    inc ecx
    jmp .write_scan

.write_scan_done:
    cmp qword [rsp + 1024], 0
    je .write_failed

    mov rax, r15
    add rax, TGFS_SECTOR_SIZE - 1
    jc .write_failed
    shr rax, 9
    mov [rsp + 1040], rax
    mov [rsp + 1032], r8
    add rax, r8
    jc .write_failed
    cmp rax, [rel tgfs_disk_sectors]
    ja .write_failed

    mov rcx, r14
    mov rdx, r15
    call tgfs_compute_checksum
    mov [rsp + 1056], rax

    mov r8, r15
    shr r8, 9
    mov [rsp + 1048], r8
    test r8, r8
    jz .write_last_sector

    mov rcx, r12
    mov rdx, [rsp + 1032]
    mov r9, r14
    call ahci_write_sectors
    jc .write_failed

.write_last_sector:
    mov eax, r15d
    and eax, TGFS_SECTOR_SIZE - 1
    test eax, eax
    jz .write_commit_registry
    mov [rsp + 1064], eax

    lea rdi, [rsp + TGFS_SECTOR_SIZE]
    xor eax, eax
    mov ecx, TGFS_SECTOR_SIZE / 8
    rep stosq

    mov rsi, r14
    mov rax, r15
    and rax, ~(TGFS_SECTOR_SIZE - 1)
    add rsi, rax
    lea rdi, [rsp + TGFS_SECTOR_SIZE]
    mov ecx, [rsp + 1064]
    rep movsb

    mov rcx, r12
    mov rdx, [rsp + 1032]
    add rdx, [rsp + 1048]
    mov r8d, 1
    lea r9, [rsp + TGFS_SECTOR_SIZE]
    call ahci_write_sectors
    jc .write_failed

.write_commit_registry:
    mov rdi, [rsp + 1024]
    mov rax, [rsp + 1032]
    mov [rdi + TGFS_ENTRY_LBA], rax
    mov [rdi + TGFS_ENTRY_SIZE_BYTES], r15
    mov rax, [rsp + 1056]
    mov [rdi + TGFS_ENTRY_CHECKSUM], rax
    inc dword [rdi + TGFS_ENTRY_VERSION]
    jnz .write_registry
    mov dword [rdi + TGFS_ENTRY_VERSION], 1

.write_registry:
    mov rcx, r12
    mov rdx, rsp
    call tgfs_write_registry_sector
    jc .write_failed

    mov [rel tgfs_last_file_size], r15
    mov rax, [rsp + 1056]
    mov [rel tgfs_last_file_checksum], rax
    mov eax, 1
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    clc
    ret

.write_failed:
    xor eax, eax
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    stc
    ret


; INPUT:
;   RCX = SATA port
;   RDX = file ID
;   R8  = NUL-terminated new name
; OUTPUT:
;   RAX = 1 on success; RAX = 0 on failure; CF indicates status
tgfs_rename_file:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, TGFS_SECTOR_SIZE

    mov r12, rcx
    mov r13d, edx
    mov r14, r8
    test r13d, r13d
    jz .rename_failed
    cmp byte [rel current_fs_type], FS_TYPE_TGFS
    jne .rename_failed

    mov rcx, r14
    call tgfs_validate_name
    test eax, eax
    jz .rename_failed
    mov r15d, eax

    mov rcx, r12
    call tgfs_validate_registry
    jc .rename_failed

    mov rcx, r12
    mov rdx, rsp
    call tgfs_read_registry_sector
    jc .rename_failed

    xor ebx, ebx
.rename_find:
    cmp ebx, TGFS_MAX_ENTRIES
    jae .rename_failed
    mov eax, ebx
    shl rax, 6
    lea rsi, [rsp + rax]
    cmp [rsi + TGFS_ENTRY_ID], r13d
    je .rename_found
    inc ebx
    jmp .rename_find

.rename_found:
    lea rdi, [rsi + TGFS_ENTRY_NAME]
    xor eax, eax
    mov ecx, 2
    rep stosq
    mov rsi, r14
    mov eax, ebx
    shl rax, 6
    lea rdi, [rsp + rax + TGFS_ENTRY_NAME]
    mov ecx, r15d
    rep movsb

    mov rcx, r12
    mov rdx, rsp
    call tgfs_write_registry_sector
    jc .rename_failed

    mov eax, 1
    add rsp, TGFS_SECTOR_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    clc
    ret

.rename_failed:
    xor eax, eax
    add rsp, TGFS_SECTOR_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    stc
    ret


; INPUT:
;   RCX = SATA port
;   RDX = file ID
; OUTPUT:
;   RAX = 1 on success; RAX = 0 on failure; CF indicates status
tgfs_delete_file:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    sub rsp, TGFS_SECTOR_SIZE

    mov r12, rcx
    mov r13d, edx
    test r13d, r13d
    jz .delete_failed
    cmp byte [rel current_fs_type], FS_TYPE_TGFS
    jne .delete_failed

    mov rcx, r12
    call tgfs_validate_registry
    jc .delete_failed

    mov rcx, r12
    mov rdx, rsp
    call tgfs_read_registry_sector
    jc .delete_failed

    xor ebx, ebx
.delete_find:
    cmp ebx, TGFS_MAX_ENTRIES
    jae .delete_failed
    mov eax, ebx
    shl rax, 6
    lea rsi, [rsp + rax]
    cmp [rsi + TGFS_ENTRY_ID], r13d
    je .delete_found
    inc ebx
    jmp .delete_find

.delete_found:
    mov rdi, rsi
    xor eax, eax
    mov ecx, TGFS_ENTRY_SIZE / 8
    rep stosq

    mov rcx, r12
    mov rdx, rsp
    call tgfs_write_registry_sector
    jc .delete_failed

    mov eax, 1
    add rsp, TGFS_SECTOR_SIZE
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    clc
    ret

.delete_failed:
    xor eax, eax
    add rsp, TGFS_SECTOR_SIZE
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    stc
    ret


; ==============================================================================
; TGFS COMPUTE XOR-64 CHECKSUM
;
; Zgodne z Tools/tgfs_writer.py:
;
; for i in range(0, len(data)-7, 8):
;     checksum ^= struct.unpack_from("<Q", data, i)[0]
;
; ==============================================================================

tgfs_compute_checksum:

    push rbx

    xor eax, eax

    test rdx, rdx
    jz .checksum_done

    cmp rdx, 8
    jb .checksum_done

    mov rbx, rdx
    shr rbx, 3


.checksum_loop:

    xor rax, [rcx]

    add rcx, 8

    dec rbx

    jnz .checksum_loop


.checksum_done:

    pop rbx

    ret


; ==============================================================================
; TGFS VERIFY CHECKSUM
;
; INPUT:
;   RCX = buffer
;   RDX = exact size
;   R8  = expected checksum
;
; OUTPUT:
;   RAX = 1 valid
;   RAX = 0 invalid
;
; ==============================================================================

tgfs_verify_checksum:

    push rbx

    mov rbx, r8

    call tgfs_compute_checksum

    cmp rax, rbx
    jne .checksum_bad

    mov eax, 1

    pop rbx

    ret


.checksum_bad:

    xor eax, eax

    pop rbx

    ret


; ==============================================================================
; TGFS LOAD AND MAP FILE
;
; INPUT:
;   RCX = SATA port
;   RDX = TGFS file ID
;   R8  = destination
;
; OUTPUT:
;   IMAGE       = file size
;   APPLICATION = destination
;   ELF64       = ELF entry point
;   PE64        = PE entry point
;   DATA        = file size
;   ERROR       = -1
;
; ==============================================================================

tgfs_load_and_map_file:

    push rbx
    push r12
    push r13
    push r14
    push r15


    mov qword [rel tgfs_last_file_size], 0
    mov qword [rel tgfs_last_file_checksum], 0


    ; ==========================================================================
    ; SAVE ARGUMENTS
    ; ==========================================================================

    mov r12, rcx
    mov r13d, edx
    mov r14, r8


    ; ==========================================================================
    ; VALIDATE DESTINATION
    ; ==========================================================================

    test r14, r14
    jz .load_error

    cmp r14, TGFS_LOAD_MIN
    jb .load_error

    cmp r14, TGFS_LOAD_MAX
    jae .load_error


    ; ==========================================================================
    ; LOCAL FRAME
    ;
    ; +000 .. +511 = registry
    ; +512          = data LBA
    ; +520          = tags
    ; +528          = file size
    ; +536          = checksum
    ; +544          = sector count
    ;
    ; ==========================================================================

    sub rsp, 552

    mov r15, rsp


    ; ==========================================================================
    ; READ REGISTRY
    ; ==========================================================================

    mov rdx, [rel tgfs_registry_lba]

    test rdx, rdx
    jz .load_error_stack

    cmp rdx, TGFS_SUPERBLOCK_LBA
    jbe .load_error_stack

    mov rax, rdx
    shr rax, 48
    test rax, rax
    jnz .load_error_stack

    cmp rdx, TGFS_DATA_START_LBA
    jae .load_error_stack

    mov rcx, r12
    mov r8, 1
    mov r9, r15

    call ahci_read_sectors

    jc .load_error_stack


    ; ==========================================================================
    ; FIND FILE
    ; ==========================================================================

    xor ebx, ebx


.find_loop:

    cmp ebx, TGFS_MAX_ENTRIES
    jae .file_not_found

    mov rdx, rbx
    shl rdx, 6

    lea rsi, [r15 + rdx]

    mov edx, [rsi + TGFS_ENTRY_ID]

    cmp edx, r13d
    je .file_found

    inc ebx

    jmp .find_loop


; ==============================================================================
; FILE NOT FOUND
; ==============================================================================

.file_not_found:

    mov qword [rel tgfs_last_file_size], 0
    mov qword [rel tgfs_last_file_checksum], 0

    mov rax, -1

    jmp .load_cleanup


; ==============================================================================
; FILE FOUND
; ==============================================================================

.file_found:

    mov r10d, [rsi + TGFS_ENTRY_TAGS]

    mov r11, [rsi + TGFS_ENTRY_LBA]

    mov rdx, [rsi + TGFS_ENTRY_SIZE_BYTES]

    mov rax, [rsi + TGFS_ENTRY_CHECKSUM]


    ; ==========================================================================
    ; VALIDATE LBA
    ; ==========================================================================

    cmp r11, TGFS_DATA_START_LBA
    jb .load_error_stack

    mov rcx, r11
    shr rcx, 48
    test rcx, rcx
    jnz .load_error_stack


    ; ==========================================================================
    ; VALIDATE FILE SIZE
    ; ==========================================================================

    cmp rdx, TGFS_MIN_FILE_SIZE
    jb .load_error_stack

    cmp rdx, TGFS_MAX_FILE_SIZE
    ja .load_error_stack


    ; ==========================================================================
    ; SAVE METADATA
    ; ==========================================================================

    mov [r15 + 512], r11
    mov [r15 + 520], r10d
    mov [r15 + 528], rdx
    mov [r15 + 536], rax

    mov [rel tgfs_last_file_size], rdx
    mov [rel tgfs_last_file_checksum], rax


    ; ==========================================================================
    ; SECTOR COUNT
    ; ==========================================================================

    mov rax, rdx

    add rax, TGFS_SECTOR_SIZE - 1

    jc .load_error_stack

    shr rax, 9

    test rax, rax
    jz .load_error_stack

    cmp rax, (TGFS_MAX_FILE_SIZE / TGFS_SECTOR_SIZE)
    ja .load_error_stack

    mov [r15 + 544], rax


    ; ==========================================================================
    ; DATA RANGE END
    ;
    ; Make sure the complete file remains inside 48-bit LBA space.
    ; ==========================================================================

    mov rcx, r11

    add rcx, rax

    jc .load_error_stack

    mov rdx, rcx
    shr rdx, 48
    test rdx, rdx
    jnz .load_error_stack


    ; ==========================================================================
    ; DESTINATION + EXACT FILE SIZE
    ; ==========================================================================

    mov rax, r14

    add rax, [r15 + 528]

    jc .load_error_stack

    cmp rax, TGFS_LOAD_MAX
    ja .load_error_stack


    ; ==========================================================================
    ; IMAGE
    ; ==========================================================================

    mov eax, [r15 + 520]

    test eax, TAG_IMAGE
    jz .check_application

    call .read_file

    jc .load_error_stack

    call .verify_loaded_file

    jc .load_error_stack

    mov rax, [rel tgfs_last_file_size]

    jmp .load_cleanup


; ==============================================================================
; APPLICATION
; ==============================================================================

.check_application:

    mov eax, [r15 + 520]

    test eax, TAG_APPLICATION
    jz .load_plain_data


    ; ==========================================================================
    ; ELF
    ; ==========================================================================

    test eax, TAG_FOREIGN_ELF
    jnz .load_elf


    ; ==========================================================================
    ; PE
    ; ==========================================================================

    test eax, TAG_FOREIGN_EXE
    jnz .load_pe


    ; ==========================================================================
    ; NATIVE APPLICATION
    ; ==========================================================================

    call .read_file

    jc .load_error_stack

    call .verify_loaded_file

    jc .load_error_stack

    mov rax, r14

    jmp .load_cleanup


; ==============================================================================
; ELF64
; ==============================================================================

.load_elf:

    call .read_file

    jc .load_error_stack

    call .verify_loaded_file

    jc .load_error_stack


    cmp dword [r14 + 0], ELF_MAGIC
    jne .load_error_stack

    cmp byte [r14 + 4], ELF_CLASS_64
    jne .load_error_stack

    cmp byte [r14 + 5], ELF_DATA_LSB
    jne .load_error_stack

    cmp byte [r14 + 6], 1
    jne .load_error_stack


    ; ==========================================================================
    ; ELF TYPE
    ; ==========================================================================

    movzx eax, word [r14 + 16]

    cmp eax, ELF_TYPE_EXEC
    je .elf_type_ok

    cmp eax, ELF_TYPE_DYN
    jne .load_error_stack


.elf_type_ok:

    cmp word [r14 + 18], ELF_MACHINE_X86_64
    jne .load_error_stack

    cmp word [r14 + 52], ELF_HEADER_SIZE
    jne .load_error_stack

    cmp word [r14 + 54], ELF_PHDR_SIZE
    jne .load_error_stack


    ; ==========================================================================
    ; PROGRAM HEADER COUNT
    ; ==========================================================================

    movzx eax, word [r14 + 56]

    test eax, eax
    jz .load_error_stack

    cmp eax, 128
    ja .load_error_stack


    ; ==========================================================================
    ; e_phoff
    ; ==========================================================================

    mov rax, [r14 + 32]

    cmp rax, [rel tgfs_last_file_size]
    jae .load_error_stack


    ; ==========================================================================
    ; PROGRAM HEADER TABLE
    ; ==========================================================================

    movzx ecx, word [r14 + 56]

    mov edx, ELF_PHDR_SIZE

    imul rcx, rdx

    jo .load_error_stack

    add rax, rcx

    jc .load_error_stack

    cmp rax, [rel tgfs_last_file_size]
    ja .load_error_stack


    ; ==========================================================================
    ; ELF ENTRY
    ;
    ; PT_LOAD mapping will be implemented later.
    ; ==========================================================================

    mov rax, [r14 + 24]

    test rax, rax
    jz .load_error_stack

    jmp .load_cleanup


; ==============================================================================
; PE32+
; ==============================================================================

.load_pe:

    call .read_file

    jc .load_error_stack

    call .verify_loaded_file

    jc .load_error_stack


    ; ==========================================================================
    ; DOS MAGIC
    ; ==========================================================================

    cmp word [r14 + 0], PE_DOS_MAGIC
    jne .load_error_stack


    ; ==========================================================================
    ; e_lfanew
    ; ==========================================================================

    mov eax, [r14 + 0x3C]

    cmp rax, [rel tgfs_last_file_size]
    jae .load_error_stack

    cmp rax, 0x100000
    ja .load_error_stack


    ; ==========================================================================
    ; PE SIGNATURE
    ; ==========================================================================

    cmp dword [r14 + rax], PE_SIGNATURE
    jne .load_error_stack


    ; ==========================================================================
    ; NUMBER OF SECTIONS
    ; ==========================================================================

    movzx ecx, word [r14 + rax + 6]

    test ecx, ecx
    jz .load_error_stack

    cmp ecx, 96
    ja .load_error_stack


    ; ==========================================================================
    ; OPTIONAL HEADER SIZE
    ; ==========================================================================

    movzx edx, word [r14 + rax + 20]

    cmp edx, 240
    jb .load_error_stack


    ; ==========================================================================
    ; OPTIONAL HEADER
    ; ==========================================================================

    add rax, 24

    jc .load_error_stack


    ; ==========================================================================
    ; PE32+
    ; ==========================================================================

    cmp word [r14 + rax], PE64_OPTIONAL_MAGIC
    jne .load_error_stack


    ; ==========================================================================
    ; ADDRESS OF ENTRY POINT
    ; ==========================================================================

    mov eax, [r14 + rax + 16]

    mov edx, eax

    mov rax, r14

    add rax, rdx

    jc .load_error_stack

    cmp rax, TGFS_LOAD_MAX
    jae .load_error_stack

    jmp .load_cleanup


; ==============================================================================
; PLAIN DATA
; ==============================================================================

.load_plain_data:

    call .read_file

    jc .load_error_stack

    call .verify_loaded_file

    jc .load_error_stack

    mov rax, [rel tgfs_last_file_size]

    jmp .load_cleanup


; ==============================================================================
; INTERNAL FILE READ
; ==============================================================================

.read_file:

    push rbx
    push r13
    push r15

    mov r13, r15

    mov rdx, [r13 + 512]

    mov r8, [r13 + 544]

    mov rcx, r12

    mov r9, r14

    call ahci_read_sectors

    jc .read_failed


    pop r15
    pop r13
    pop rbx

    clc
    ret


.read_failed:

    pop r15
    pop r13
    pop rbx

    stc
    ret


; ==============================================================================
; VERIFY LOADED FILE
; ==============================================================================

.verify_loaded_file:

    push rbx
    push r12

    mov r12, [r15 + 528]

    mov rbx, [r15 + 536]

    mov rcx, r14

    mov rdx, r12

    mov r8, rbx

    call tgfs_verify_checksum

    test eax, eax

    jz .verify_failed


    pop r12
    pop rbx

    clc
    ret


.verify_failed:

    pop r12
    pop rbx

    stc
    ret


; ==============================================================================
; ERROR
; ==============================================================================

.load_error_stack:

    add rsp, 552


.load_error:

    mov qword [rel tgfs_last_file_size], 0
    mov qword [rel tgfs_last_file_checksum], 0

    mov rax, -1

    jmp .load_exit


; ==============================================================================
; CLEANUP
; ==============================================================================

.load_cleanup:

    add rsp, 552


.load_exit:

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx

    ret


; ==============================================================================
; SYSCALL COMPATIBILITY LAYER
; ==============================================================================

syscall_compatibility_layer:

    cmp rax, 0
    je .sys_read

    cmp rax, 1
    je .sys_write

    cmp rax, 9
    je .sys_mmap

    cmp rax, 11
    je .sys_munmap

    cmp rax, 12
    je .sys_brk

    cmp rax, 60
    je .sys_exit

    cmp rax, 231
    je .sys_exit

    mov rax, -1

    ret


; ==============================================================================
; SYS_WRITE
;
; RDI = fd
; RSI = buffer
; RDX = count
; ==============================================================================

.sys_write:

    cmp rdi, 1
    je .stdout

    cmp rdi, 2
    je .stdout

    mov rax, -1

    ret


.stdout:

    push rsi
    push rdx

    call shell_print

    pop rdx
    pop rsi

    mov rax, rdx

    ret


; ==============================================================================
; SYS_READ
;
; RDI = fd
; RSI = buffer
; RDX = count
; ==============================================================================

.sys_read:

    test rsi, rsi
    jz .read_error

    test rdx, rdx
    jz .read_error


    push rdi
    push rsi
    push rdx

    call hid_get_last_key

    pop rdx
    pop rsi
    pop rdi


    test al, al
    jz .read_empty

    mov [rsi], al

    mov eax, 1

    ret


.read_empty:

    xor eax, eax

    ret


.read_error:

    mov rax, -1

    ret


; ==============================================================================
; SYS_MMAP
; ==============================================================================

.sys_mmap:

    call pmm_alloc_page

    ret


; ==============================================================================
; SYS_MUNMAP
; ==============================================================================

.sys_munmap:

    test rdi, rdi
    jz .munmap_error

    mov rcx, rdi

    call pmm_free_page

    xor eax, eax

    ret


.munmap_error:

    mov rax, -1

    ret


; ==============================================================================
; SYS_BRK
; ==============================================================================

.sys_brk:

    mov rax, -1

    ret


; ==============================================================================
; SYS_EXIT
; ==============================================================================

.sys_exit:

    cli


.exit_halt:

    hlt

    jmp .exit_halt