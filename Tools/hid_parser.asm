; ==============================================================================
;        BLITRUM OS - HID PARSER
; ==============================================================================
; Architektura: x86-64
; Składnia:     NASM Intel
;
; Obsługuje:
;   - USB HID Keyboard Boot Protocol
;   - USB HID Mouse Boot Protocol
;   - Scancode -> ASCII
;   - Shift
;   - dynamiczną rozdzielczość ekranu
; ==============================================================================

bits 64

section .text

global hid_init
global hid_parse_keyboard
global hid_parse_mouse
global hid_get_mouse_x
global hid_get_mouse_y
global hid_get_last_key
global hid_get_mouse_buttons
global hid_ps2_mouse_init
global hid_poll_ps2_mouse
global mouse_x
global mouse_y

extern usb_pop_event
extern screen_width
extern screen_height


; ==============================================================================
; MODIFIERS
; ==============================================================================

MOD_LCTRL   equ 0x01
MOD_LSHIFT  equ 0x02
MOD_LALT    equ 0x04
MOD_RCTRL   equ 0x10
MOD_RSHIFT  equ 0x20
MOD_RALT    equ 0x40

PS2_STATUS_PORT equ 0x64
PS2_DATA_PORT   equ 0x60

PS2_LEFT_SHIFT  equ 0x01
PS2_RIGHT_SHIFT equ 0x02


; ==============================================================================
; DATA
; ==============================================================================

section .data

align 8

mouse_x:
    dq 0

mouse_y:
    dq 0

mouse_buttons:
    db 0

last_keycode:
    db 0

last_scancode:
    db 0

modifier_state:
    db 0

ps2_shift_state:
    db 0

ps2_caps_lock:
    db 0

ps2_caps_down:
    db 0

ps2_mouse_enabled:
    db 0

ps2_mouse_packet_index:
    db 0

align 4
ps2_mouse_packet:
    times 4 db 0


; ==============================================================================
; HID -> ASCII
; ==============================================================================

align 16

scancode_table:

    ; 0x00 - 0x07
    db 0,0,0,0,'a','b','c','d'

    ; 0x08 - 0x0F
    db 'e','f','g','h','i','j','k','l'

    ; 0x10 - 0x17
    db 'm','n','o','p','q','r','s','t'

    ; 0x18 - 0x1F
    db 'u','v','w','x','y','z','1','2'

    ; 0x20 - 0x27
    db '3','4','5','6','7','8','9','0'

    ; 0x28 - 0x2F
    db 13,27,8,9,' ','-','=','['

    ; 0x30 - 0x37
    db ']',0,0,';',39,'`',',','/'

    ; 0x38 - 0x3F
    db 0,0,0,0,0,0,0,0

    ; 0x40 - 0x47
    db 0,0,0,0,0,0,0,0

    ; 0x48 - 0x4F
    db 0,0,0,0,0,0,0,0

    ; 0x50 - 0x57
    db 0,0,0,0,'/','*','-','+'

    ; 0x58 - 0x5F
    db 13,'1','2','3','4','5','6','7'

    ; 0x60 - 0x67
    db '8','9','0','.',0,0,0,0


align 16

scancode_shift_table:

    ; 0x00 - 0x07
    db 0,0,0,0,'A','B','C','D'

    ; 0x08 - 0x0F
    db 'E','F','G','H','I','J','K','L'

    ; 0x10 - 0x17
    db 'M','N','O','P','Q','R','S','T'

    ; 0x18 - 0x1F
    db 'U','V','W','X','Y','Z','!','@'

    ; 0x20 - 0x27
    db '#','$','%','^','&','*','(',')'

    ; 0x28 - 0x2F
    db 13,27,8,9,' ','_','+','{'

    ; 0x30 - 0x37
    db '}',0,0,':',34,'~','<','?'

    ; 0x38 - 0x3F
    db 0,0,0,0,0,0,0,0

    ; 0x40 - 0x47
    db 0,0,0,0,0,0,0,0

    ; 0x48 - 0x4F
    db 0,0,0,0,0,0,0,0

    ; 0x50 - 0x57
    db 0,0,0,0,'/','*','-','+'

    ; 0x58 - 0x5F
    db 13,'1','2','3','4','5','6','7'

    ; 0x60 - 0x67
    db '8','9','0','.',0,0,0,0


align 16

ps2_set1_table:
    db 0, 27, '1', '2', '3', '4', '5', '6'
    db '7', '8', '9', '0', '-', '=', 8, 9
    db 'q', 'w', 'e', 'r', 't', 'y', 'u', 'i'
    db 'o', 'p', '[', ']', 13, 0, 'a', 's'
    db 'd', 'f', 'g', 'h', 'j', 'k', 'l', ';'
    db 39, '`', 0, 0x5C, 'z', 'x', 'c', 'v'
    db 'b', 'n', 'm', ',', '.', '/', 0, '*'
    db 0, ' ', 0, 0, 0, 0, 0, 0

ps2_set1_shift_table:
    db 0, 27, '!', '@', '#', '$', '%', '^'
    db '&', '*', '(', ')', '_', '+', 8, 9
    db 'Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I'
    db 'O', 'P', '{', '}', 13, 0, 'A', 'S'
    db 'D', 'F', 'G', 'H', 'J', 'K', 'L', ':'
    db 34, '~', 0, '|', 'Z', 'X', 'C', 'V'
    db 'B', 'N', 'M', '<', '>', '?', 0, '*'
    db 0, ' ', 0, 0, 0, 0, 0, 0


; ==============================================================================
; HID INIT
;
; Ustawia kursor na środku rzeczywistej rozdzielczości.
; ==============================================================================

section .text

hid_init:

    push rax
    push rbx

    ; --------------------------------------------------------------------------
    ; X = width / 2
    ; --------------------------------------------------------------------------

    mov eax, [screen_width]

    shr eax, 1

    mov [mouse_x], rax

    ; --------------------------------------------------------------------------
    ; Y = height / 2
    ; --------------------------------------------------------------------------

    mov eax, [screen_height]

    shr eax, 1

    mov [mouse_y], rax

    mov byte [mouse_buttons], 0
    mov byte [last_keycode], 0
    mov byte [last_scancode], 0
    mov byte [modifier_state], 0
    mov byte [ps2_shift_state], 0
    mov byte [ps2_caps_lock], 0
    mov byte [ps2_caps_down], 0
    mov byte [ps2_mouse_enabled], 0
    mov byte [ps2_mouse_packet_index], 0

    call hid_ps2_mouse_init

    pop rbx
    pop rax

    ret


; ==============================================================================
; KEYBOARD
;
; RCX = adres raportu 8 bajtów
;
; Bajt 0:
;   modyfikatory
;
; Bajt 1:
;   reserved
;
; Bajt 2-7:
;   HID Usage IDs
;
; RAX = ASCII
; RAX = 0 -> brak klawisza
; ==============================================================================

hid_parse_keyboard:

    push rbx
    push rcx
    push rsi

    mov rsi, rcx

    ; --------------------------------------------------------------------------
    ; Modifier
    ; --------------------------------------------------------------------------

    movzx eax, byte [rsi]

    mov [modifier_state], al

    ; --------------------------------------------------------------------------
    ; Pierwszy klawisz
    ; --------------------------------------------------------------------------

    movzx ebx, byte [rsi + 2]

    test ebx, ebx

    jz .no_key

    ; Tablica ma wpisy do 0x67.
    cmp ebx, 0x67

    ja .no_key

    ; --------------------------------------------------------------------------
    ; Shift?
    ; --------------------------------------------------------------------------

    mov al, [modifier_state]

    test al, MOD_LSHIFT | MOD_RSHIFT

    jnz .use_shift


    ; --------------------------------------------------------------------------
    ; Bez Shift
    ; --------------------------------------------------------------------------

    lea rsi, [rel scancode_table]

    movzx eax, byte [rsi + rbx]

    jmp .got_key


; ==============================================================================
; SHIFT
; ==============================================================================

.use_shift:

    lea rsi, [rel scancode_shift_table]

    movzx eax, byte [rsi + rbx]


; ==============================================================================
; KEY GOT
; ==============================================================================

.got_key:

    test al, al

    jz .no_key

    mov [last_keycode], al

    mov [last_scancode], bl

    jmp .exit


.no_key:

    xor rax, rax


.exit:

    pop rsi
    pop rcx
    pop rbx

    ret


; ==============================================================================
; MOUSE
;
; RCX = adres raportu 4 bajtów
;
; Bajt 0 = buttons
; Bajt 1 = delta X
; Bajt 2 = delta Y
; Bajt 3 = wheel
;
; RAX:
;   high32 = Y
;   low32  = X
; ==============================================================================

hid_parse_mouse:

    push rbx
    push rcx
    push rdx
    push rsi

    mov rsi, rcx

    ; --------------------------------------------------------------------------
    ; Buttons
    ; --------------------------------------------------------------------------

    movzx eax, byte [rsi]

    mov [mouse_buttons], al

    ; --------------------------------------------------------------------------
    ; Delta X
    ; --------------------------------------------------------------------------

    movsx rbx, byte [rsi + 1]

    ; --------------------------------------------------------------------------
    ; Delta Y
    ; --------------------------------------------------------------------------

    movsx rdx, byte [rsi + 2]


    ; ==========================================================================
    ; X
    ; ==========================================================================

    mov rax, [mouse_x]

    add rax, rbx

    ; Jeśli X < 0
    js .x_min

    ; width == 0 -> nie można ustalić zakresu
    cmp dword [screen_width], 0

    je .x_ok

    ; X >= width?
    mov ebx, [screen_width]

    cmp rax, rbx

    jl .x_ok

    ; X = width - 1
    dec rbx

    mov rax, rbx

    jmp .x_ok


.x_min:

    xor rax, rax


.x_ok:

    mov [mouse_x], rax


    ; ==========================================================================
    ; Y
    ; ==========================================================================

    mov rax, [mouse_y]

    add rax, rdx

    ; Jeśli Y < 0
    js .y_min

    ; height == 0
    cmp dword [screen_height], 0

    je .y_ok

    ; Y >= height?
    mov edx, [screen_height]

    cmp rax, rdx

    jl .y_ok

    ; Y = height - 1
    dec rdx

    mov rax, rdx

    jmp .y_ok


.y_min:

    xor rax, rax


.y_ok:

    mov [mouse_y], rax


    ; ==========================================================================
    ; Zwróć pozycję
    ; ==========================================================================

    mov rax, [mouse_y]

    shl rax, 32

    or rax, [mouse_x]


    pop rsi
    pop rdx
    pop rcx
    pop rbx

    ret


; ==============================================================================
; GET MOUSE X
; ==============================================================================

hid_get_mouse_x:

    mov rax, [mouse_x]

    ret


; ==============================================================================
; GET MOUSE Y
; ==============================================================================

hid_get_mouse_y:

    mov rax, [mouse_y]

    ret


; ==============================================================================
; GET LAST KEY
;
; RAX = ASCII
;
; Po odczycie wartość jest zerowana.
; ==============================================================================

hid_get_last_key:

    movzx rax, byte [last_keycode]

    mov byte [last_keycode], 0

    test al, al
    jnz .done

    push rbx
    push rdx

    mov dx, PS2_STATUS_PORT
    in al, dx

    test al, 1
    jz .no_key

    test al, 0x20
    jnz .mouse_byte

    test al, 0xC0
    jnz .discard_byte

    mov dx, PS2_DATA_PORT
    in al, dx

    cmp al, 0xE0
    je .no_key

    cmp al, 0xE1
    je .no_key

    cmp al, 0x2A
    je .left_shift_on

    cmp al, 0x36
    je .right_shift_on

    cmp al, 0xAA
    je .left_shift_off

    cmp al, 0xB6
    je .right_shift_off

    cmp al, 0x3A
    je .caps_lock_on

    cmp al, 0xBA
    je .caps_lock_off

    test al, 0x80
    jnz .no_key

    cmp al, 0x3C
    je .f2_key

    cmp al, 0x3F
    ja .no_key

    movzx ebx, al
    test byte [ps2_shift_state], PS2_LEFT_SHIFT | PS2_RIGHT_SHIFT
    jz .normal_key

    lea rdx, [rel ps2_set1_shift_table]
    movzx eax, byte [rdx + rbx]
    jmp .apply_caps_lock

.normal_key:
    lea rdx, [rel ps2_set1_table]
    movzx eax, byte [rdx + rbx]

.apply_caps_lock:
    test al, al
    jz .no_key

    cmp byte [ps2_caps_lock], 0
    je .done_saved

    cmp al, 'a'
    jb .check_uppercase

    cmp al, 'z'
    ja .check_uppercase

    sub al, 'a' - 'A'
    jmp .done_saved

.check_uppercase:
    cmp al, 'A'
    jb .done_saved

    cmp al, 'Z'
    ja .done_saved

    add al, 'a' - 'A'
    jmp .done_saved

.f2_key:
    mov eax, 0x80
    jmp .done_saved

.left_shift_on:
    or byte [ps2_shift_state], PS2_LEFT_SHIFT
    jmp .no_key

.right_shift_on:
    or byte [ps2_shift_state], PS2_RIGHT_SHIFT
    jmp .no_key

.left_shift_off:
    and byte [ps2_shift_state], ~PS2_LEFT_SHIFT
    jmp .no_key

.right_shift_off:
    and byte [ps2_shift_state], ~PS2_RIGHT_SHIFT
    jmp .no_key

.caps_lock_on:
    cmp byte [ps2_caps_down], 0
    jne .no_key

    xor byte [ps2_caps_lock], 1
    mov byte [ps2_caps_down], 1
    jmp .no_key

.caps_lock_off:
    mov byte [ps2_caps_down], 0

.mouse_byte:
    mov dx, PS2_DATA_PORT
    in al, dx
    call hid_ps2_mouse_consume_byte
    jmp .no_key

.discard_byte:
    mov dx, PS2_DATA_PORT
    in al, dx

.no_key:
    xor eax, eax

.done_saved:
    pop rdx
    pop rbx

.done:
    ret


; Enables the i8042 auxiliary port and starts PS/2 mouse streaming.
hid_ps2_mouse_init:

    push rbx
    push rcx
    push rdx

    call hid_ps2_wait_input_clear
    test eax, eax
    jz .init_failed

    mov dx, PS2_STATUS_PORT
    mov al, 0xA8
    out dx, al

    mov al, 0xF6
    call hid_ps2_send_mouse_command
    test eax, eax
    jz .init_failed

    mov al, 0xF4
    call hid_ps2_send_mouse_command
    test eax, eax
    jz .init_failed

    mov byte [ps2_mouse_enabled], 1
    mov eax, 1
    jmp .init_done

.init_failed:
    mov byte [ps2_mouse_enabled], 0
    xor eax, eax

.init_done:
    pop rdx
    pop rcx
    pop rbx
    ret


hid_ps2_wait_input_clear:

    mov ecx, 0x10000

.wait_input:
    mov dx, PS2_STATUS_PORT
    in al, dx
    test al, 0x02
    jz .input_ready

    dec ecx
    jnz .wait_input

    xor eax, eax
    ret

.input_ready:
    mov eax, 1
    ret


; AL = PS/2 mouse command, RAX = 1 on ACK.
hid_ps2_send_mouse_command:

    push rbx
    mov bl, al

    call hid_ps2_wait_input_clear
    test eax, eax
    jz .send_failed

    mov dx, PS2_STATUS_PORT
    mov al, 0xD4
    out dx, al

    call hid_ps2_wait_input_clear
    test eax, eax
    jz .send_failed

    mov dx, PS2_DATA_PORT
    mov al, bl
    out dx, al

    mov ecx, 0x10000
.wait_ack:
    mov dx, PS2_STATUS_PORT
    in al, dx
    test al, 0x01
    jnz .read_ack

    dec ecx
    jnz .wait_ack
    jmp .send_failed

.read_ack:
    mov dx, PS2_DATA_PORT
    in al, dx
    cmp al, 0xFA
    jne .send_failed

    mov eax, 1
    pop rbx
    ret

.send_failed:
    xor eax, eax
    pop rbx
    ret


; Polls only auxiliary bytes, leaving keyboard bytes for hid_get_last_key.
hid_poll_ps2_mouse:

    cmp byte [ps2_mouse_enabled], 1
    jne .poll_done

    push rax
    push rcx
    push rdx

    mov ecx, 8
.poll_byte:
    mov dx, PS2_STATUS_PORT
    in al, dx
    test al, 0x01
    jz .poll_exit
    test al, 0x20
    jz .poll_exit

    mov dx, PS2_DATA_PORT
    in al, dx
    call hid_ps2_mouse_consume_byte

    dec ecx
    jnz .poll_byte

.poll_exit:
    pop rdx
    pop rcx
    pop rax

.poll_done:
    ret


; AL = one byte from the PS/2 auxiliary packet stream.
hid_ps2_mouse_consume_byte:

    push rbx

    mov bl, [ps2_mouse_packet_index]
    cmp bl, 0
    jne .mouse_packet_next

    test al, 0x08
    jz .mouse_byte_done
    test al, 0xC0
    jnz .mouse_byte_done

    mov [ps2_mouse_packet], al
    mov byte [ps2_mouse_packet_index], 1
    jmp .mouse_byte_done

.mouse_packet_next:
    cmp bl, 1
    jne .mouse_packet_y

    mov [ps2_mouse_packet + 1], al
    mov byte [ps2_mouse_packet_index], 2
    jmp .mouse_byte_done

.mouse_packet_y:
    mov [ps2_mouse_packet + 2], al
    mov byte [ps2_mouse_packet_index], 0

    neg byte [ps2_mouse_packet + 2]
    lea rcx, [rel ps2_mouse_packet]
    call hid_parse_mouse

.mouse_byte_done:
    pop rbx
    ret


; ==============================================================================
; GET MOUSE BUTTONS
; ==============================================================================

hid_get_mouse_buttons:

    movzx rax, byte [mouse_buttons]

    ret