bits 64

section .text

global desktop_init
global desktop_run
global desktop_return_home

extern gui_draw_string
extern gui_draw_cursor
extern gui_cursor_forget
extern gui_fill_rect
extern gui_get_backbuffer_addr
extern gui_refresh_screen
extern screen_width
extern screen_height
extern screen_pps

extern hid_get_last_key
extern hid_get_mouse_x
extern hid_get_mouse_y
extern hid_get_mouse_buttons
extern hid_poll_ps2_mouse

extern ac97_init
extern ac97_play_tone
extern ac97_stop
extern ac97_is_playing

extern bsod_test

extern tgfs_create_file
extern tgfs_write_file
extern tgfs_rename_file
extern tgfs_delete_file

extern shell_init
extern shell_run

extern ahci_get_active_port
extern tgfs_list_files
extern tgfs_load_and_map_file
extern tgfs_last_file_size
extern lapic_timer_get_ticks

MODE_HOME       equ 0
MODE_FILES      equ 1
MODE_TEXT       equ 2
MODE_IMAGE      equ 3
MODE_AUDIO      equ 4
MODE_VIDEO      equ 5
MODE_TERMINAL   equ 6
MODE_EDITOR     equ 7
FILE_ACTION_CREATE equ 1
FILE_ACTION_RENAME equ 2
FILE_ACTION_DELETE equ 3
FILE_OPERATION_SUCCESS equ 1
FILE_OPERATION_FAILED equ 2
EDITOR_STATUS_SAVED equ 1
EDITOR_STATUS_FAILED equ 2
EDITOR_STATUS_OPEN_ERROR equ 3
EDITOR_STATUS_FULL equ 4
EDITOR_BUFFER_SIZE equ 4096

TAG_APPLICATION equ 0x00000004
TAG_IMAGE       equ 0x00000008
TAG_AUDIO       equ 0x00000010
TAG_VIDEO       equ 0x00000020
TAG_TEXT        equ 0x00000040

TGFS_ENTRY_SIZE equ 64
TGFS_MAX_ENTRIES equ 8
TGFS_LOAD_MIN   equ 0x04000000
DESKTOP_TICKS_PER_SECOND equ 2000

COLOR_DESKTOP   equ 0x0000101020204040
COLOR_TOOLBAR   equ 0x0000000040407070
COLOR_STATUS    equ 0x0000000030305050
COLOR_BUTTON    equ 0x0000A0A0A0A0A0A0
COLOR_SELECTED  equ 0x000060609090C0C0
COLOR_TEXT      equ 0x0000FFFFFFFFFFFF
COLOR_DARK_TEXT equ 0x0000000000000000
COLOR_CLOSE     equ 0x0000C04040404040
COLOR_WINDOW_BODY equ 0x0000C0C0C0C0C0C0
COLOR_WINDOW_TITLE equ 0x000040408080B0B0
COLOR_GREEN     equ 0x00004040B0B04040
COLOR_YELLOW    equ 0x0000D0D090904040

WINDOW_X        equ 20
WINDOW_Y        equ 36
WINDOW_MARGIN_X equ 40
WINDOW_MARGIN_Y equ 76
FILE_LOAD_ADDR  equ TGFS_LOAD_MIN

section .data

desktop_mode:
    dd MODE_HOME
desktop_return_mode:
    dd MODE_HOME
desktop_selection:
    dd 0
desktop_file_count:
    dd 0
desktop_tgfs_port:
    dq 0
desktop_file_size:
    dq 0
desktop_current_id:
    dd 0
desktop_file_operation_id:
    dd 0
desktop_current_tags:
    dd 0
desktop_redraw_needed:
    db 0
desktop_tgfs_available:
    db 0
desktop_file_error:
    db 0
desktop_previous_buttons:
    db 0
desktop_video_paused:
    db 0
desktop_sound_playing:
    db 0
desktop_sound_error:
    db 0
desktop_file_action:
    db 0
desktop_file_operation_status:
    db 0
align 8
desktop_previous_mouse_x:
    dq 0
desktop_previous_mouse_y:
    dq 0
desktop_video_last_tick:
    dq 0
desktop_video_ticks_per_frame:
    dq 1
desktop_video_frame_index:
    dd 0
desktop_video_frame_count:
    dd 0
desktop_video_width:
    dd 0
desktop_video_height:
    dd 0
desktop_video_fps:
    dd 0
desktop_bmp_width:
    dd 0
desktop_bmp_height:
    dd 0
desktop_bmp_row_size:
    dd 0
desktop_bmp_offset:
    dd 0

desktop_title:
    db "BLITRUM DESKTOP", 0
desktop_status:
    db "TAB selects  ENTER opens  F files  P picture  A sound  V video  T terminal", 0
desktop_home_title:
    db "Blitrum 64 - DOS style desktop", 0
desktop_files_title:
    db "File Manager - TGFS", 0
desktop_text_title:
    db "Text Viewer", 0
desktop_image_title:
    db "Picture Viewer", 0
desktop_audio_title:
    db "Sound Test", 0
desktop_video_title:
    db "Movie Test", 0
desktop_home_hint:
    db "Select an app with mouse or keyboard. Bundled files are on the TGFS data disk.", 0
desktop_files_hint:
    db "Click rows/buttons or W/S, Enter, N/R/D; Esc back", 0
desktop_no_tgfs:
    db "TGFS test disk is not mounted.", 0
desktop_tgfs_hint:
    db "Attach build/Blitrum/test-data.img as the first SATA disk.", 0
desktop_empty_files:
    db "No files found on this TGFS volume.", 0
desktop_text_hint:
    db "Press E or click Edit to change this text. Esc returns.", 0
desktop_editor_title:
    db "Text Editor", 0
desktop_editor_hint:
    db "Type at the end; Enter adds a line; Backspace deletes; F2 saves; Esc discards.", 0
desktop_editor_saved:
    db "Saved to TGFS.", 0
desktop_editor_save_error:
    db "Save failed. Check disk space and the TGFS volume.", 0
desktop_editor_open_error:
    db "Editing supports tagged text files up to 4 KiB.", 0
desktop_editor_full:
    db "Editor limit reached (4 KiB).", 0
desktop_text_edit_label:
    db "Edit (E)", 0
desktop_editor_save_label:
    db "Save (F2)", 0
desktop_editor_cancel_label:
    db "Cancel (Esc)", 0
desktop_bmp_error:
    db "Unsupported BMP: expected an uncompressed 24-bit bitmap.", 0
desktop_wav_error:
    db "This file is not a RIFF/WAVE sample.", 0
desktop_bmv_error:
    db "Unsupported Blitrum movie file.", 0
desktop_audio_hint:
    db "Play sends a test tone through the AC'97 speakers or headphones.", 0
desktop_audio_playing:
    db "Tone playing. Press Space or Stop to silence.", 0
desktop_audio_idle:
    db "Select a tone. Esc returns to the file list.", 0
desktop_audio_unavailable:
    db "AC'97 audio unavailable; enable the QEMU sound device.", 0
desktop_video_hint:
    db "Space or click the picture to pause/resume; Esc returns.", 0
desktop_terminal_hint:
    db "Press Esc to return to the desktop.", 0
desktop_error_text:
    db "Could not load file from TGFS.", 0
desktop_file_prompt_new:
    db "Enter file name (Enter saves, Esc cancels):", 0
desktop_file_prompt_rename:
    db "Enter new name (Enter saves, Esc cancels):", 0
desktop_file_prompt_delete:
    db "Delete selected file? Press Y to confirm or N to cancel.", 0
desktop_file_operation_success:
    db "File operation completed.", 0
desktop_file_operation_error:
    db "Operation failed: check disk, name, and available space.", 0
desktop_file_new_label:
    db "New", 0
desktop_file_rename_label:
    db "Rename", 0
desktop_file_delete_label:
    db "Delete", 0
desktop_new_file_content:
    db "Created in Blitrum OS desktop file manager.", 10
desktop_new_file_content_size equ $ - desktop_new_file_content
desktop_home_files:
    db "File Manager", 0
desktop_home_picture:
    db "Picture Test", 0
desktop_home_sound:
    db "Sound Test", 0
desktop_home_video:
    db "Movie Test", 0
desktop_home_terminal:
    db "Command Shell", 0
desktop_home_bsod:
    db "BSOD Test (#UD 6)", 0
desktop_play_440:
    db "Play 440 Hz", 0
desktop_play_880:
    db "Play 880 Hz", 0
desktop_stop_sound_label:
    db "Stop", 0
desktop_file_prefix:
    db "TGFS file: ", 0
desktop_supported_bmv:
    db "BLITMV1", 0
desktop_close_label:
    db "X", 0
desktop_current_name:
    times 17 db 0

section .bss

align 16
desktop_files:
    resb TGFS_ENTRY_SIZE * TGFS_MAX_ENTRIES
desktop_text_line:
    resb 80
desktop_file_input:
    resb 16
desktop_file_input_length:
    resd 1
align 16
desktop_editor_buffer:
    resb EDITOR_BUFFER_SIZE
desktop_editor_length:
    resd 1
desktop_editor_status:
    resb 1

section .text

desktop_init:
    mov dword [rel desktop_mode], MODE_HOME
    mov dword [rel desktop_selection], 0
    mov byte [rel desktop_previous_buttons], 0
    mov byte [rel desktop_redraw_needed], 1
    mov byte [rel desktop_sound_playing], 0
    mov byte [rel desktop_sound_error], 0
    mov byte [rel desktop_file_action], 0
    mov byte [rel desktop_file_operation_status], 0
    mov dword [rel desktop_file_input_length], 0
    mov dword [rel desktop_editor_length], 0
    mov byte [rel desktop_editor_status], 0
    call ac97_init
    call desktop_refresh_file_list
    call desktop_render
    ret


desktop_run:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    call hid_poll_ps2_mouse

    call hid_get_mouse_x
    mov r12, rax
    call hid_get_mouse_y
    mov r13, rax

    mov r14d, 0
    cmp r12, [rel desktop_previous_mouse_x]
    je .same_mouse_x
    mov r14d, 1
.same_mouse_x:
    cmp r13, [rel desktop_previous_mouse_y]
    je .same_mouse_y
    mov r14d, 1
.same_mouse_y:
    mov [rel desktop_previous_mouse_x], r12
    mov [rel desktop_previous_mouse_y], r13

    call hid_get_mouse_buttons
    mov bl, al
    mov al, [rel desktop_previous_buttons]
    mov [rel desktop_previous_buttons], bl
    test bl, 1
    jz .mouse_done
    test al, 1
    jnz .mouse_done

    cmp dword [rel desktop_mode], MODE_TERMINAL
    je .mouse_done

    mov rcx, r12
    mov rdx, r13
    call desktop_handle_mouse

.mouse_done:
    cmp byte [rel desktop_sound_playing], 1
    jne .sound_poll_done
    call ac97_is_playing
    test eax, eax
    jnz .sound_poll_done
    mov byte [rel desktop_sound_playing], 0
    mov byte [rel desktop_redraw_needed], 1

.sound_poll_done:
    cmp dword [rel desktop_mode], MODE_TERMINAL
    jne .handle_desktop_key

    call shell_run
    jmp .animate_video

.handle_desktop_key:
    call hid_get_last_key
    test al, al
    jz .animate_video

    call desktop_handle_key

.animate_video:
    cmp dword [rel desktop_mode], MODE_VIDEO
    jne .update_screen
    cmp byte [rel desktop_file_error], 1
    je .update_screen
    cmp byte [rel desktop_video_paused], 1
    je .update_screen

    call lapic_timer_get_ticks
    mov r15, rax
    sub rax, [rel desktop_video_last_tick]
    cmp rax, [rel desktop_video_ticks_per_frame]
    jb .update_screen

    mov [rel desktop_video_last_tick], r15
    inc dword [rel desktop_video_frame_index]
    mov eax, [rel desktop_video_frame_index]
    cmp eax, [rel desktop_video_frame_count]
    jb .video_frame_ready
    mov dword [rel desktop_video_frame_index], 0
.video_frame_ready:
    mov byte [rel desktop_redraw_needed], 1

.update_screen:
    cmp byte [rel desktop_redraw_needed], 1
    jne .update_cursor

    mov byte [rel desktop_redraw_needed], 0
    call desktop_render
    jmp .run_done

.update_cursor:
    cmp r14d, 1
    jne .run_done
    cmp dword [rel desktop_mode], MODE_TERMINAL
    je .run_done

    mov rcx, r12
    mov rdx, r13
    call gui_draw_cursor
    call gui_refresh_screen

.run_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_return_home:
    call desktop_stop_sound
    mov dword [rel desktop_mode], MODE_HOME
    mov dword [rel desktop_selection], 0
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_refresh_file_list:
    mov byte [rel desktop_tgfs_available], 0
    mov dword [rel desktop_file_count], 0

    call ahci_get_active_port
    jc .files_unavailable

    mov [rel desktop_tgfs_port], rax
    mov rcx, rax
    lea rdx, [rel desktop_files]
    call tgfs_list_files
    jc .files_unavailable

    mov [rel desktop_file_count], eax
    mov byte [rel desktop_tgfs_available], 1
    ret

.files_unavailable:
    ret


desktop_begin_file_create:
    cmp byte [rel desktop_tgfs_available], 1
    jne .begin_failed

    mov byte [rel desktop_file_action], FILE_ACTION_CREATE
    mov dword [rel desktop_file_operation_id], 0
    mov byte [rel desktop_file_operation_status], 0
    call desktop_clear_file_input
    mov byte [rel desktop_redraw_needed], 1
    ret

.begin_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_begin_file_rename:
    cmp byte [rel desktop_tgfs_available], 1
    jne .begin_failed
    mov eax, [rel desktop_selection]
    cmp eax, [rel desktop_file_count]
    jae .begin_failed

    shl rax, 6
    lea rdx, [rel desktop_files]
    mov eax, [rdx + rax]
    mov [rel desktop_file_operation_id], eax
    mov byte [rel desktop_file_action], FILE_ACTION_RENAME
    mov byte [rel desktop_file_operation_status], 0
    call desktop_clear_file_input
    mov byte [rel desktop_redraw_needed], 1
    ret

.begin_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_begin_file_delete:
    cmp byte [rel desktop_tgfs_available], 1
    jne .begin_failed
    mov eax, [rel desktop_selection]
    cmp eax, [rel desktop_file_count]
    jae .begin_failed

    shl rax, 6
    lea rdx, [rel desktop_files]
    mov eax, [rdx + rax]
    mov [rel desktop_file_operation_id], eax
    mov byte [rel desktop_file_action], FILE_ACTION_DELETE
    mov byte [rel desktop_file_operation_status], 0
    call desktop_clear_file_input
    mov byte [rel desktop_redraw_needed], 1
    ret

.begin_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_clear_file_input:
    mov dword [rel desktop_file_input_length], 0
    mov byte [rel desktop_file_input], 0
    ret


desktop_apply_file_create:
    mov rcx, [rel desktop_tgfs_port]
    lea rdx, [rel desktop_file_input]
    lea r8, [rel desktop_new_file_content]
    mov r9d, desktop_new_file_content_size
    mov r10d, TAG_TEXT
    call tgfs_create_file
    jc .operation_failed

    mov [rel desktop_file_operation_id], eax
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_SUCCESS
    jmp desktop_finish_file_operation

.operation_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    jmp desktop_finish_file_operation


desktop_apply_file_rename:
    mov rcx, [rel desktop_tgfs_port]
    mov edx, [rel desktop_file_operation_id]
    lea r8, [rel desktop_file_input]
    call tgfs_rename_file
    jc .operation_failed

    mov byte [rel desktop_file_operation_status], FILE_OPERATION_SUCCESS
    jmp desktop_finish_file_operation

.operation_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    jmp desktop_finish_file_operation


desktop_apply_file_delete:
    mov rcx, [rel desktop_tgfs_port]
    mov edx, [rel desktop_file_operation_id]
    call tgfs_delete_file
    jc .operation_failed

    mov byte [rel desktop_file_operation_status], FILE_OPERATION_SUCCESS
    jmp desktop_finish_file_operation

.operation_failed:
    mov byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    jmp desktop_finish_file_operation


desktop_enter_editor:
    mov eax, [rel desktop_current_tags]
    test eax, TAG_TEXT
    jz .editor_unavailable

    mov rax, [rel desktop_file_size]
    cmp rax, EDITOR_BUFFER_SIZE
    ja .editor_unavailable

    mov [rel desktop_editor_length], eax
    mov rcx, rax
    mov rsi, FILE_LOAD_ADDR
    lea rdi, [rel desktop_editor_buffer]
    rep movsb
    mov byte [rel desktop_editor_status], 0
    mov dword [rel desktop_mode], MODE_EDITOR
    mov byte [rel desktop_redraw_needed], 1
    ret

.editor_unavailable:
    mov byte [rel desktop_editor_status], EDITOR_STATUS_OPEN_ERROR
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_save_editor:
    push rsi
    push rdi
    push rax

    cmp dword [rel desktop_editor_length], 0
    je .save_failed

    mov rcx, [rel desktop_tgfs_port]
    mov edx, [rel desktop_current_id]
    lea r8, [rel desktop_editor_buffer]
    mov r9d, [rel desktop_editor_length]
    call tgfs_write_file
    jc .save_failed

    mov eax, [rel desktop_editor_length]
    mov [rel desktop_file_size], rax
    lea rsi, [rel desktop_editor_buffer]
    mov rdi, FILE_LOAD_ADDR
    mov rcx, rax
    rep movsb
    mov byte [rdi], 0

    call desktop_refresh_file_list
    mov byte [rel desktop_editor_status], EDITOR_STATUS_SAVED
    jmp .save_done

.save_failed:
    mov byte [rel desktop_editor_status], EDITOR_STATUS_FAILED

.save_done:
    mov byte [rel desktop_redraw_needed], 1
    pop rax
    pop rdi
    pop rsi
    ret


desktop_cancel_editor:
    mov dword [rel desktop_mode], MODE_TEXT
    mov byte [rel desktop_editor_status], 0
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_finish_file_operation:
    mov byte [rel desktop_file_action], 0
    call desktop_clear_file_input
    call desktop_refresh_file_list
    mov eax, [rel desktop_file_operation_id]
    call desktop_select_file_id
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_select_file_id:
    test eax, eax
    jz .select_clamp
    mov edx, eax
    xor ecx, ecx

.select_find:
    cmp ecx, [rel desktop_file_count]
    jae .select_clamp
    mov eax, ecx
    shl rax, 6
    lea rsi, [rel desktop_files]
    cmp [rsi + rax], edx
    je .select_found
    inc ecx
    jmp .select_find

.select_found:
    mov [rel desktop_selection], ecx
    ret

.select_clamp:
    mov eax, [rel desktop_file_count]
    test eax, eax
    jnz .select_check_index
    mov dword [rel desktop_selection], 0
    ret

.select_check_index:
    mov ecx, [rel desktop_selection]
    cmp ecx, eax
    jb .select_done
    dec eax
    mov [rel desktop_selection], eax

.select_done:
    ret


desktop_render:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    cmp dword [rel desktop_mode], MODE_TERMINAL
    jne .draw_desktop
    call gui_cursor_forget
    call gui_refresh_screen
    jmp .render_done

.draw_desktop:
    call gui_cursor_forget
    call desktop_clear_screen
    call desktop_draw_header

    mov eax, [rel desktop_mode]
    cmp eax, MODE_HOME
    je .draw_home
    cmp eax, MODE_FILES
    je .draw_files
    cmp eax, MODE_TEXT
    je .draw_text
    cmp eax, MODE_EDITOR
    je .draw_text
    cmp eax, MODE_IMAGE
    je .draw_image
    cmp eax, MODE_AUDIO
    je .draw_audio
    cmp eax, MODE_VIDEO
    je .draw_video
    jmp .draw_home

.draw_home:
    call desktop_render_home
    jmp .draw_cursor

.draw_files:
    call desktop_render_files
    jmp .draw_cursor

.draw_text:
    call desktop_render_text
    jmp .draw_cursor

.draw_image:
    call desktop_render_image
    jmp .draw_cursor

.draw_audio:
    call desktop_render_audio
    jmp .draw_cursor

.draw_video:
    call desktop_render_video

.draw_cursor:
    call hid_get_mouse_x
    mov rcx, rax
    call hid_get_mouse_y
    mov rdx, rax
    call gui_draw_cursor
    call gui_refresh_screen

.render_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_clear_screen:
    push rax
    push rcx
    push rdx
    push rdi

    call gui_get_backbuffer_addr
    test rax, rax
    jz .clear_done

    mov rdi, rax
    mov eax, [screen_height]
    mov edx, [screen_pps]
    mul edx
    test edx, edx
    jnz .clear_done

    mov rcx, rax
    mov rax, COLOR_DESKTOP
    rep stosq

.clear_done:
    pop rdi
    pop rdx
    pop rcx
    pop rax
    ret


desktop_draw_header:
    push rcx
    push rdx
    push r8
    push r9
    push rsi

    xor ecx, ecx
    xor edx, edx
    mov r8d, [screen_width]
    mov r9d, 28
    mov rsi, COLOR_TOOLBAR
    call gui_fill_rect

    mov ecx, 12
    mov edx, 5
    mov r8, COLOR_TEXT
    lea rsi, [rel desktop_title]
    call gui_draw_string

    xor ecx, ecx
    mov eax, [screen_height]
    sub eax, 24
    mov edx, eax
    mov r8d, [screen_width]
    mov r9d, 24
    mov rsi, COLOR_STATUS
    call gui_fill_rect

    mov ecx, 12
    mov eax, [screen_height]
    sub eax, 20
    mov edx, eax
    mov r8, COLOR_TEXT
    lea rsi, [rel desktop_status]
    call gui_draw_string

    pop rsi
    pop r9
    pop r8
    pop rdx
    pop rcx
    ret


desktop_draw_window:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r10
    push r12

    mov r12, rsi
    mov ecx, WINDOW_X
    mov edx, WINDOW_Y + 24
    mov r8d, [screen_width]
    sub r8d, WINDOW_MARGIN_X
    mov r9d, [screen_height]
    sub r9d, WINDOW_MARGIN_Y
    sub r9d, 24
    mov rsi, COLOR_WINDOW_BODY
    call gui_fill_rect

    mov ecx, WINDOW_X
    mov edx, WINDOW_Y
    mov r8d, [screen_width]
    sub r8d, WINDOW_MARGIN_X
    mov r9d, 24
    mov rsi, COLOR_WINDOW_TITLE
    call gui_fill_rect

    mov ecx, WINDOW_X + 8
    mov edx, WINDOW_Y + 4
    mov r8, COLOR_TEXT
    mov rsi, r12
    call gui_draw_string

    mov eax, [screen_width]
    sub eax, 46
    mov r10d, eax
    mov ecx, r10d
    mov edx, WINDOW_Y + 3
    mov r8d, 20
    mov r9d, 18
    mov rsi, COLOR_CLOSE
    call gui_fill_rect

    mov ecx, r10d
    add ecx, 6
    mov edx, WINDOW_Y + 4
    mov r8, COLOR_TEXT
    lea rsi, [rel desktop_close_label]
    call gui_draw_string

    pop r12
    pop r10
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_draw_button:
    push rax
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push rsi
    push rdi
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi
    mov r13d, ecx
    mov r14d, edx
    mov r15d, r8d
    mov ebx, r9d
    mov r11, r10

    mov rsi, r11
    call gui_fill_rect

    mov ecx, r13d
    add ecx, 8
    mov edx, r14d
    add edx, 4
    mov r8, COLOR_DARK_TEXT
    mov rsi, r12
    call gui_draw_string

    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop rdi
    pop rsi
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_render_home:
    push rax
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push rsi

    lea rsi, [rel desktop_home_title]
    call desktop_draw_window

    mov ecx, WINDOW_X + 20
    mov edx, WINDOW_Y + 38
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_home_hint]
    call gui_draw_string

    mov ecx, 48
    mov edx, 104
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_BUTTON
    cmp dword [rel desktop_selection], 0
    jne .home_file_color
    mov r10, COLOR_SELECTED
.home_file_color:
    lea rsi, [rel desktop_home_files]
    call desktop_draw_button

    mov ecx, 48
    mov edx, 158
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_BUTTON
    cmp dword [rel desktop_selection], 1
    jne .home_picture_color
    mov r10, COLOR_SELECTED
.home_picture_color:
    lea rsi, [rel desktop_home_picture]
    call desktop_draw_button

    mov ecx, 48
    mov edx, 212
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_BUTTON
    cmp dword [rel desktop_selection], 2
    jne .home_sound_color
    mov r10, COLOR_SELECTED
.home_sound_color:
    lea rsi, [rel desktop_home_sound]
    call desktop_draw_button

    mov ecx, 48
    mov edx, 266
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_BUTTON
    cmp dword [rel desktop_selection], 3
    jne .home_video_color
    mov r10, COLOR_SELECTED
.home_video_color:
    lea rsi, [rel desktop_home_video]
    call desktop_draw_button

    mov ecx, 48
    mov edx, 320
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_BUTTON
    cmp dword [rel desktop_selection], 4
    jne .home_terminal_color
    mov r10, COLOR_SELECTED
.home_terminal_color:
    lea rsi, [rel desktop_home_terminal]
    call desktop_draw_button

    mov ecx, 48
    mov edx, 374
    mov r8d, 240
    mov r9d, 40
    mov r10, COLOR_CLOSE
    cmp dword [rel desktop_selection], 5
    jne .home_bsod_color
    mov r10, COLOR_SELECTED
.home_bsod_color:
    lea rsi, [rel desktop_home_bsod]
    call desktop_draw_button

    pop rsi
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rax
    ret


desktop_render_files:
    push rax
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    push r12
    push rsi

    lea rsi, [rel desktop_files_title]
    call desktop_draw_window

    mov ecx, WINDOW_X + 20
    mov edx, WINDOW_Y + 34
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_files_hint]
    call gui_draw_string

    cmp byte [rel desktop_tgfs_available], 1
    je .files_available

    mov ecx, WINDOW_X + 20
    mov edx, WINDOW_Y + 74
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_no_tgfs]
    call gui_draw_string
    mov ecx, WINDOW_X + 20
    mov edx, WINDOW_Y + 96
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_tgfs_hint]
    call gui_draw_string
    jmp .files_done

.files_available:
    cmp dword [rel desktop_file_count], 0
    jne .files_loop_start

    mov ecx, WINDOW_X + 20
    mov edx, WINDOW_Y + 74
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_empty_files]
    call gui_draw_string
    jmp .files_controls

.files_loop_start:
    xor r12d, r12d
.files_loop:
    cmp r12d, [rel desktop_file_count]
    jae .files_controls

    mov eax, r12d
    shl rax, 6
    lea rsi, [rel desktop_files]
    add rsi, rax
    add rsi, 8

    mov ecx, WINDOW_X + 24
    mov eax, r12d
    imul eax, 28
    add eax, WINDOW_Y + 72
    mov edx, eax
    mov r8d, 400
    mov r9d, 24
    mov r10, COLOR_BUTTON
    cmp r12d, [rel desktop_selection]
    jne .file_color_ready
    mov r10, COLOR_SELECTED
.file_color_ready:
    call desktop_draw_button

    inc r12d
    jmp .files_loop

.files_controls:
    mov ecx, 48
    mov edx, 350
    mov r8d, 88
    mov r9d, 32
    mov r10, COLOR_GREEN
    lea rsi, [rel desktop_file_new_label]
    call desktop_draw_button

    mov ecx, 150
    mov edx, 350
    mov r8d, 104
    mov r9d, 32
    mov r10, COLOR_YELLOW
    lea rsi, [rel desktop_file_rename_label]
    call desktop_draw_button

    mov ecx, 272
    mov edx, 350
    mov r8d, 100
    mov r9d, 32
    mov r10, COLOR_CLOSE
    lea rsi, [rel desktop_file_delete_label]
    call desktop_draw_button

    cmp byte [rel desktop_file_operation_status], FILE_OPERATION_SUCCESS
    je .files_operation_success
    cmp byte [rel desktop_file_operation_status], FILE_OPERATION_FAILED
    je .files_operation_error
    jmp .files_action_prompt

.files_operation_success:
    mov ecx, WINDOW_X + 24
    mov edx, 396
    mov r8, COLOR_GREEN
    lea rsi, [rel desktop_file_operation_success]
    call gui_draw_string
    jmp .files_action_prompt

.files_operation_error:
    mov ecx, WINDOW_X + 24
    mov edx, 396
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_file_operation_error]
    call gui_draw_string

.files_action_prompt:
    cmp byte [rel desktop_file_action], FILE_ACTION_CREATE
    je .files_prompt_new
    cmp byte [rel desktop_file_action], FILE_ACTION_RENAME
    je .files_prompt_rename
    cmp byte [rel desktop_file_action], FILE_ACTION_DELETE
    je .files_prompt_delete
    jmp .files_done

.files_prompt_new:
    mov ecx, WINDOW_X + 24
    mov edx, 430
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_file_prompt_new]
    call gui_draw_string
    jmp .files_draw_input

.files_prompt_rename:
    mov ecx, WINDOW_X + 24
    mov edx, 430
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_file_prompt_rename]
    call gui_draw_string

.files_draw_input:
    mov ecx, WINDOW_X + 24
    mov edx, 454
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_file_input]
    call gui_draw_string
    jmp .files_done

.files_prompt_delete:
    mov ecx, WINDOW_X + 24
    mov edx, 430
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_file_prompt_delete]
    call gui_draw_string

.files_done:
    pop rsi
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_render_text:
    push rax
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rsi

    cmp dword [rel desktop_mode], MODE_EDITOR
    jne .text_view_title
    lea rsi, [rel desktop_editor_title]
    jmp .text_title_ready

.text_view_title:
    lea rsi, [rel desktop_text_title]

.text_title_ready:
    call desktop_draw_window
    call desktop_draw_current_file_name

    cmp byte [rel desktop_file_error], 0
    jne .text_error

    cmp dword [rel desktop_mode], MODE_EDITOR
    jne .text_file_buffer
    lea r12, [rel desktop_editor_buffer]
    mov r13d, [rel desktop_editor_length]
    jmp .text_size_ready

.text_file_buffer:
    mov r12, FILE_LOAD_ADDR
    mov r13, [rel desktop_file_size]
    cmp r13, 4096
    jbe .text_size_ready
    mov r13, 4096
.text_size_ready:
    xor ebx, ebx
    cmp dword [rel desktop_mode], MODE_EDITOR
    jne .text_init_scan

    mov rsi, r12
    mov rcx, r13
    xor r10d, r10d
    xor r9d, r9d
.editor_count_scan:
    test rcx, rcx
    jz .editor_count_done
    mov al, [rsi]
    inc rsi
    dec rcx
    cmp al, 13
    je .editor_count_scan
    cmp al, 10
    je .editor_count_newline
    cmp r10d, 72
    jb .editor_count_character
    inc r9d
    xor r10d, r10d
.editor_count_character:
    inc r10d
    jmp .editor_count_scan
.editor_count_newline:
    inc r9d
    xor r10d, r10d
    jmp .editor_count_scan
.editor_count_done:
    test r10d, r10d
    jz .editor_count_offset
    inc r9d
.editor_count_offset:
    cmp r9d, 22
    jbe .text_init_scan
    mov ebx, r9d
    sub ebx, 22

.text_init_scan:
    xor r14d, r14d
    xor r15d, r15d

.text_scan:
    test r13, r13
    jz .text_flush_final

    mov al, [r12]
    inc r12
    dec r13

    cmp al, 13
    je .text_scan
    cmp al, 10
    je .text_flush_line

    cmp r14d, 72
    jae .text_flush_line_keep_char

    lea rdi, [rel desktop_text_line]
    mov [rdi + r14], al
    inc r14d
    jmp .text_scan

.text_flush_line_keep_char:
    dec r12
    inc r13

.text_flush_line:
    lea rdi, [rel desktop_text_line]
    mov byte [rdi + r14], 0
    cmp r15d, ebx
    jb .text_skip_line
    mov ecx, WINDOW_X + 24
    mov eax, r15d
    sub eax, ebx
    imul eax, 18
    add eax, WINDOW_Y + 76
    mov edx, eax
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_text_line]
    call gui_draw_string
.text_skip_line:
    inc r15d
    xor r14d, r14d
    cmp r15d, 22
    jb .text_scan
    jmp .text_done

.text_flush_final:
    cmp r14d, 0
    je .text_done
    lea rdi, [rel desktop_text_line]
    mov byte [rdi + r14], 0
    cmp r15d, ebx
    jb .text_done
    mov ecx, WINDOW_X + 24
    mov eax, r15d
    sub eax, ebx
    imul eax, 18
    add eax, WINDOW_Y + 76
    mov edx, eax
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_text_line]
    call gui_draw_string
    jmp .text_done

.text_error:
    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 78
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_error_text]
    call gui_draw_string

.text_done:
    cmp dword [rel desktop_mode], MODE_EDITOR
    je .editor_controls

    mov ecx, 48
    mov edx, 660
    mov r8d, 120
    mov r9d, 32
    mov r10, COLOR_GREEN
    lea rsi, [rel desktop_text_edit_label]
    call desktop_draw_button

    cmp byte [rel desktop_editor_status], EDITOR_STATUS_OPEN_ERROR
    jne .text_view_hint
    mov ecx, 190
    mov edx, 668
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_editor_open_error]
    call gui_draw_string

.text_view_hint:
    mov ecx, WINDOW_X + 24
    mov edx, [screen_height]
    sub edx, 58
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_text_hint]
    call gui_draw_string
    jmp .text_done_exit

.editor_controls:
    mov ecx, 48
    mov edx, 660
    mov r8d, 120
    mov r9d, 32
    mov r10, COLOR_GREEN
    lea rsi, [rel desktop_editor_save_label]
    call desktop_draw_button

    mov ecx, 184
    mov edx, 660
    mov r8d, 140
    mov r9d, 32
    mov r10, COLOR_CLOSE
    lea rsi, [rel desktop_editor_cancel_label]
    call desktop_draw_button

    mov ecx, 340
    mov edx, 668
    mov r8, COLOR_DARK_TEXT
    mov al, [rel desktop_editor_status]
    cmp al, EDITOR_STATUS_SAVED
    je .editor_saved
    cmp al, EDITOR_STATUS_FAILED
    je .editor_failed
    cmp al, EDITOR_STATUS_FULL
    je .editor_full
    jmp .editor_hint

.editor_saved:
    lea rsi, [rel desktop_editor_saved]
    jmp .editor_status_text
.editor_failed:
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_editor_save_error]
    jmp .editor_status_text
.editor_full:
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_editor_full]
.editor_status_text:
    call gui_draw_string

.editor_hint:
    mov ecx, WINDOW_X + 24
    mov edx, [screen_height]
    sub edx, 58
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_editor_hint]
    call gui_draw_string

.text_done_exit:

    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_draw_current_file_name:
    push rcx
    push rdx
    push r8
    push rsi

    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 52
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_file_prefix]
    call gui_draw_string

    mov ecx, WINDOW_X + 112
    mov edx, WINDOW_Y + 52
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_current_name]
    call gui_draw_string

    pop rsi
    pop r8
    pop rdx
    pop rcx
    ret


desktop_render_image:
    push rax
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rsi

    lea rsi, [rel desktop_image_title]
    call desktop_draw_window
    call desktop_draw_current_file_name

    cmp byte [rel desktop_file_error], 0
    jne .image_error

    call desktop_draw_bmp
    test eax, eax
    jnz .image_error
    jmp .image_done

.image_error:
    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 82
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_bmp_error]
    call gui_draw_string

.image_done:
    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_draw_bmp:
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rsi
    push rdi

    mov rsi, FILE_LOAD_ADDR
    cmp word [rsi], 0x4D42
    jne .bmp_invalid
    cmp word [rsi + 28], 24
    jne .bmp_invalid
    cmp dword [rsi + 30], 0
    jne .bmp_invalid

    mov r12d, [rsi + 18]
    mov r13d, [rsi + 22]
    test r12d, r12d
    jz .bmp_invalid
    test r13d, r13d
    jz .bmp_invalid
    test r13d, 0x80000000
    jnz .bmp_invalid
    cmp r12d, [screen_width]
    jae .bmp_invalid
    cmp r13d, [screen_height]
    jae .bmp_invalid

    mov eax, r12d
    imul eax, 3
    add eax, 3
    and eax, -4
    mov r14d, eax
    mov r15d, [rsi + 10]
    mov [rel desktop_bmp_offset], r15d

    mov eax, r14d
    mul r13d
    test edx, edx
    jnz .bmp_invalid
    add rax, r15
    cmp rax, [rel desktop_file_size]
    ja .bmp_invalid

    mov eax, [screen_width]
    sub eax, r12d
    shr eax, 1
    mov r15d, eax
    mov eax, [screen_height]
    sub eax, r13d
    shr eax, 1
    mov ebx, eax

    call gui_get_backbuffer_addr
    test rax, rax
    jz .bmp_invalid
    mov rdi, rax
    mov eax, ebx
    mov edx, [screen_pps]
    mul edx
    test edx, edx
    jnz .bmp_invalid
    add eax, r15d
    jc .bmp_invalid
    shl rax, 3
    add rdi, rax

    xor r9d, r9d
.bmp_y:
    cmp r9d, r13d
    jae .bmp_ok

    mov eax, r13d
    dec eax
    sub eax, r9d
    imul eax, r14d
    mov r10, FILE_LOAD_ADDR
    mov eax, [rel desktop_bmp_offset]
    add r10, rax
    mov eax, r13d
    dec eax
    sub eax, r9d
    imul eax, r14d
    add r10, rax

    xor r11d, r11d
.bmp_x:
    cmp r11d, r12d
    jae .bmp_next_y

    mov eax, r11d
    lea rax, [rax + rax * 2]

    movzx eax, byte [r10 + rax + 2]
    imul eax, 257
    shl rax, 32
    mov r8, rax

    mov eax, r11d
    lea rax, [rax + rax * 2]
    movzx eax, byte [r10 + rax + 1]
    imul eax, 257
    shl rax, 16
    or r8, rax

    mov eax, r11d
    lea rax, [rax + rax * 2]
    movzx eax, byte [r10 + rax]
    imul eax, 257
    or r8, rax

    mov eax, r11d
    shl rax, 3
    mov [rdi + rax], r8

    inc r11d
    jmp .bmp_x

.bmp_next_y:
    mov eax, [screen_pps]
    shl rax, 3
    add rdi, rax
    inc r9d
    jmp .bmp_y

.bmp_ok:
    xor eax, eax
    jmp .bmp_done

.bmp_invalid:
    mov byte [rel desktop_file_error], 1
    mov eax, 1

.bmp_done:
    pop rdi
    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    ret


desktop_render_audio:
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push rsi

    lea rsi, [rel desktop_audio_title]
    call desktop_draw_window
    call desktop_draw_current_file_name

    mov rsi, FILE_LOAD_ADDR
    cmp dword [rsi], 0x46464952
    jne .audio_error
    cmp dword [rsi + 8], 0x45564157
    jne .audio_error

    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 82
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_audio_hint]
    call gui_draw_string

    mov ecx, 48
    mov edx, 182
    mov r8d, 140
    mov r9d, 36
    mov r10, COLOR_GREEN
    lea rsi, [rel desktop_play_440]
    call desktop_draw_button

    mov ecx, 200
    mov edx, 182
    mov r8d, 140
    mov r9d, 36
    mov r10, COLOR_YELLOW
    lea rsi, [rel desktop_play_880]
    call desktop_draw_button

    mov ecx, 352
    mov edx, 182
    mov r8d, 100
    mov r9d, 36
    mov r10, COLOR_CLOSE
    lea rsi, [rel desktop_stop_sound_label]
    call desktop_draw_button

    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 142
    mov r8, COLOR_DARK_TEXT
    cmp byte [rel desktop_sound_error], 1
    je .audio_unavailable
    cmp byte [rel desktop_sound_playing], 1
    jne .audio_idle_text
    lea rsi, [rel desktop_audio_playing]
    jmp .audio_status
.audio_idle_text:
    lea rsi, [rel desktop_audio_idle]
.audio_status:
    call gui_draw_string
    jmp .audio_done

.audio_unavailable:
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_audio_unavailable]
    call gui_draw_string
    jmp .audio_done

.audio_error:
    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 82
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_wav_error]
    call gui_draw_string

.audio_done:
    pop rsi
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    ret


desktop_render_video:
    push rcx
    push rdx
    push r8
    push rsi

    lea rsi, [rel desktop_video_title]
    call desktop_draw_window
    call desktop_draw_current_file_name

    cmp byte [rel desktop_file_error], 0
    jne .video_error

    call desktop_draw_bmv
    test eax, eax
    jnz .video_error

    mov ecx, WINDOW_X + 24
    mov edx, [screen_height]
    sub edx, 54
    mov r8, COLOR_DARK_TEXT
    lea rsi, [rel desktop_video_hint]
    call gui_draw_string
    jmp .video_done

.video_error:
    mov ecx, WINDOW_X + 24
    mov edx, WINDOW_Y + 82
    mov r8, COLOR_CLOSE
    lea rsi, [rel desktop_bmv_error]
    call gui_draw_string

.video_done:
    pop rsi
    pop r8
    pop rdx
    pop rcx
    ret


desktop_draw_bmv:
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    push rsi

    mov rsi, FILE_LOAD_ADDR
    cmp dword [rsi], 0x54494C42
    jne .bmv_invalid
    cmp dword [rsi + 4], 0x0031564D
    jne .bmv_invalid

    movzx r12d, word [rsi + 8]
    movzx r13d, word [rsi + 10]
    movzx r14d, word [rsi + 12]
    movzx r15d, word [rsi + 14]

    test r12d, r12d
    jz .bmv_invalid
    test r13d, r13d
    jz .bmv_invalid
    test r14d, r14d
    jz .bmv_invalid
    test r15d, r15d
    jz .bmv_invalid
    cmp r12d, [screen_width]
    jae .bmv_invalid
    cmp r13d, [screen_height]
    jae .bmv_invalid
    cmp r14d, 60
    ja .bmv_invalid
    cmp r15d, 120
    ja .bmv_invalid

    mov eax, r12d
    imul rax, r13
    shl rax, 1
    imul rax, r15
    add rax, 16
    cmp rax, [rel desktop_file_size]
    ja .bmv_invalid

    mov [rel desktop_video_width], r12d
    mov [rel desktop_video_height], r13d
    mov [rel desktop_video_fps], r14d
    mov [rel desktop_video_frame_count], r15d

    mov eax, DESKTOP_TICKS_PER_SECOND
    xor edx, edx
    div r14d
    test eax, eax
    jnz .bmv_interval_ready
    mov eax, 1
.bmv_interval_ready:
    mov [rel desktop_video_ticks_per_frame], rax

    mov eax, [rel desktop_video_frame_index]
    cmp eax, r15d
    jb .bmv_frame_ready
    mov dword [rel desktop_video_frame_index], 0
.bmv_frame_ready:

    mov eax, r12d
    imul eax, r13d
    shl rax, 1
    mov ecx, [rel desktop_video_frame_index]
    imul rcx, rax
    lea r12, [FILE_LOAD_ADDR + 16]
    add r12, rcx

    mov eax, [screen_width]
    sub eax, [rel desktop_video_width]
    shr eax, 1
    mov r14d, eax
    mov eax, [screen_height]
    sub eax, [rel desktop_video_height]
    shr eax, 1
    mov r15d, eax

    call gui_get_backbuffer_addr
    test rax, rax
    jz .bmv_invalid
    mov rdi, rax
    mov eax, r15d
    mov edx, [screen_pps]
    mul edx
    test edx, edx
    jnz .bmv_invalid
    add eax, r14d
    jc .bmv_invalid
    shl rax, 3
    add rdi, rax

    xor r9d, r9d
.bmv_y:
    cmp r9d, [rel desktop_video_height]
    jae .bmv_ok

    xor r10d, r10d
.bmv_x:
    cmp r10d, [rel desktop_video_width]
    jae .bmv_next_y

    mov eax, r9d
    imul eax, [rel desktop_video_width]
    add eax, r10d
    movzx eax, word [r12 + rax * 2]

    mov ebx, eax
    shr ebx, 11
    and ebx, 31
    imul ebx, 2114
    shl rbx, 32
    mov r8, rbx

    mov ebx, eax
    shr ebx, 5
    and ebx, 63
    imul ebx, 1040
    shl rbx, 16
    or r8, rbx

    and eax, 31
    imul eax, 2114
    or r8, rax

    mov eax, r10d
    shl rax, 3
    mov [rdi + rax], r8

    inc r10d
    jmp .bmv_x

.bmv_next_y:
    mov eax, [screen_pps]
    shl rax, 3
    add rdi, rax
    inc r9d
    jmp .bmv_y

.bmv_ok:
    xor eax, eax
    jmp .bmv_done

.bmv_invalid:
    mov byte [rel desktop_file_error], 1
    mov eax, 1

.bmv_done:
    pop rsi
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
    pop rbx
    ret


desktop_handle_mouse:
    push rax
    push rbx
    push rcx
    push rdx
    push r10
    push r11

    mov r10d, ecx
    mov r11d, edx

    cmp dword [rel desktop_mode], MODE_HOME
    je .mouse_home
    cmp dword [rel desktop_mode], MODE_FILES
    je .mouse_files
    cmp dword [rel desktop_mode], MODE_AUDIO
    je .mouse_audio
    cmp dword [rel desktop_mode], MODE_VIDEO
    je .mouse_video
    cmp dword [rel desktop_mode], MODE_EDITOR
    je .mouse_editor
    cmp dword [rel desktop_mode], MODE_TEXT
    je .mouse_text

    jmp .mouse_close_check

.mouse_text:
    cmp r10d, 48
    jb .mouse_close_check
    cmp r10d, 168
    jae .mouse_close_check
    cmp r11d, 660
    jb .mouse_close_check
    cmp r11d, 692
    jae .mouse_close_check
    call desktop_enter_editor
    jmp .mouse_done

.mouse_editor:
    cmp r11d, 660
    jb .mouse_close_check
    cmp r11d, 692
    jae .mouse_close_check
    cmp r10d, 48
    jb .mouse_close_check
    cmp r10d, 168
    jb .mouse_save_editor
    cmp r10d, 184
    jb .mouse_close_check
    cmp r10d, 324
    jae .mouse_close_check
    call desktop_cancel_editor
    jmp .mouse_done

.mouse_save_editor:
    call desktop_save_editor
    jmp .mouse_done

.mouse_home:
    cmp r10d, 48
    jb .mouse_done
    cmp r10d, 288
    jae .mouse_done
    cmp r11d, 104
    jb .mouse_done
    mov eax, r11d
    sub eax, 104
    xor edx, edx
    mov ecx, 54
    div ecx
    cmp eax, 6
    jae .mouse_done
    mov [rel desktop_selection], eax
    call desktop_open_selected_app
    jmp .mouse_done

.mouse_files:
    cmp byte [rel desktop_file_action], 0
    jne .mouse_file_modal
    cmp r11d, 350
    jb .mouse_file_rows
    cmp r11d, 382
    jae .mouse_file_rows
    cmp r10d, 48
    jb .mouse_done
    cmp r10d, 136
    jb .mouse_new_file
    cmp r10d, 150
    jb .mouse_done
    cmp r10d, 254
    jb .mouse_rename_file
    cmp r10d, 272
    jb .mouse_done
    cmp r10d, 372
    jae .mouse_done
    call desktop_begin_file_delete
    jmp .mouse_done

.mouse_new_file:
    call desktop_begin_file_create
    jmp .mouse_done

.mouse_rename_file:
    call desktop_begin_file_rename
    jmp .mouse_done

.mouse_file_modal:
    cmp r11d, WINDOW_Y + 72
    jae .mouse_done
    jmp .mouse_close_check

.mouse_file_rows:
    cmp r10d, WINDOW_X + 24
    jb .mouse_close_check
    cmp r11d, WINDOW_Y + 72
    jb .mouse_close_check
    mov eax, r11d
    sub eax, WINDOW_Y + 72
    xor edx, edx
    mov ecx, 28
    div ecx
    cmp eax, [rel desktop_file_count]
    jae .mouse_done
    mov [rel desktop_selection], eax
    call desktop_open_file
    jmp .mouse_done

.mouse_close_check:
    mov eax, [screen_width]
    sub eax, 46
    cmp r10d, eax
    jb .mouse_done
    add eax, 20
    cmp r10d, eax
    jae .mouse_done
    cmp r11d, WINDOW_Y
    jb .mouse_done
    cmp r11d, WINDOW_Y + 24
    jae .mouse_done
    call desktop_close_active
    jmp .mouse_done

.mouse_audio:
    cmp r11d, 182
    jb .mouse_close_check
    cmp r11d, 218
    jae .mouse_close_check
    cmp r10d, 48
    jb .mouse_close_check
    cmp r10d, 188
    jb .play_440
    cmp r10d, 200
    jb .mouse_done
    cmp r10d, 340
    jb .play_880
    cmp r10d, 352
    jb .mouse_done
    cmp r10d, 452
    jae .mouse_close_check
    call desktop_stop_sound
    mov byte [rel desktop_redraw_needed], 1
    jmp .mouse_done
.play_440:
    mov ecx, 440
    call desktop_start_sound
    mov byte [rel desktop_redraw_needed], 1
    jmp .mouse_done
.play_880:
    mov ecx, 880
    call desktop_start_sound
    mov byte [rel desktop_redraw_needed], 1
    jmp .mouse_done

.mouse_video:
    cmp r11d, WINDOW_Y + 24
    jb .mouse_close_check
    xor byte [rel desktop_video_paused], 1
    mov byte [rel desktop_redraw_needed], 1

.mouse_done:
    pop r11
    pop r10
    pop rdx
    pop rcx
    pop rbx
    pop rax
    ret


desktop_handle_key:
    push rax
    push rbx

    cmp dword [rel desktop_mode], MODE_HOME
    je .key_home
    cmp dword [rel desktop_mode], MODE_FILES
    je .key_files
    cmp dword [rel desktop_mode], MODE_AUDIO
    je .key_audio
    cmp dword [rel desktop_mode], MODE_VIDEO
    je .key_video
    cmp dword [rel desktop_mode], MODE_EDITOR
    je .key_editor
    cmp dword [rel desktop_mode], MODE_TEXT
    je .key_text

    cmp al, 27
    je .key_close
    cmp al, 8
    je .key_close
    jmp .key_done

.key_text:
    cmp al, 27
    je .key_close
    cmp al, 8
    je .key_close
    cmp al, 'e'
    je .key_enter_editor
    cmp al, 'E'
    jne .key_done
.key_enter_editor:
    call desktop_enter_editor
    jmp .key_done

.key_editor:
    cmp al, 0x80
    je .key_save_editor
    cmp al, 27
    je .key_cancel_editor
    cmp al, 8
    je .key_editor_backspace
    cmp al, 13
    je .key_editor_newline
    cmp al, 0x20
    jb .key_done
    cmp al, 0x7E
    ja .key_done
    jmp .key_editor_append

.key_editor_newline:
    mov al, 10
.key_editor_append:
    mov ecx, [rel desktop_editor_length]
    cmp ecx, EDITOR_BUFFER_SIZE
    jae .key_editor_full
    lea rbx, [rel desktop_editor_buffer]
    mov [rbx + rcx], al
    inc ecx
    mov [rel desktop_editor_length], ecx
    mov byte [rel desktop_editor_status], 0
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_editor_backspace:
    mov ecx, [rel desktop_editor_length]
    test ecx, ecx
    jz .key_done
    dec ecx
    mov [rel desktop_editor_length], ecx
    lea rbx, [rel desktop_editor_buffer]
    mov byte [rbx + rcx], 0
    mov byte [rel desktop_editor_status], 0
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_editor_full:
    mov byte [rel desktop_editor_status], EDITOR_STATUS_FULL
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_save_editor:
    call desktop_save_editor
    jmp .key_done

.key_cancel_editor:
    call desktop_cancel_editor
    jmp .key_done

.key_home:
    cmp al, 9
    je .key_tab
    cmp al, 13
    je .key_open_app
    cmp al, 'f'
    je .key_shortcut_files
    cmp al, 'p'
    je .key_picture
    cmp al, 'a'
    je .key_sound
    cmp al, 'v'
    je .key_shortcut_video
    cmp al, 't'
    je .key_terminal
    jmp .key_done

.key_tab:
    inc dword [rel desktop_selection]
    cmp dword [rel desktop_selection], 6
    jb .key_redraw
    mov dword [rel desktop_selection], 0
.key_redraw:
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_open_app:
    call desktop_open_selected_app
    jmp .key_done

.key_shortcut_files:
    mov dword [rel desktop_selection], 0
    mov dword [rel desktop_mode], MODE_FILES
    call desktop_refresh_file_list
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_picture:
    mov eax, 3
    call desktop_open_file_by_id
    jmp .key_done

.key_sound:
    mov eax, 4
    call desktop_open_file_by_id
    jmp .key_done

.key_shortcut_video:
    mov eax, 6
    call desktop_open_file_by_id
    jmp .key_done

.key_terminal:
    call desktop_enter_terminal
    jmp .key_done

.key_files:
    cmp byte [rel desktop_file_action], 0
    jne .key_file_action
    cmp al, 27
    je .key_close
    cmp al, 8
    je .key_close
    cmp al, 13
    je .key_open_file
    cmp al, 'w'
    je .key_file_up
    cmp al, 'k'
    je .key_file_up
    cmp al, 's'
    je .key_file_down
    cmp al, 'j'
    je .key_file_down
    cmp al, 'n'
    je .key_begin_file_create
    cmp al, 'r'
    je .key_begin_file_rename
    cmp al, 'd'
    je .key_begin_file_delete
    jmp .key_done

.key_file_up:
    cmp dword [rel desktop_selection], 0
    je .key_done
    dec dword [rel desktop_selection]
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_file_down:
    mov eax, [rel desktop_selection]
    inc eax
    cmp eax, [rel desktop_file_count]
    jae .key_done
    mov [rel desktop_selection], eax
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_open_file:
    call desktop_open_file
    jmp .key_done

.key_begin_file_create:
    call desktop_begin_file_create
    jmp .key_done

.key_begin_file_rename:
    call desktop_begin_file_rename
    jmp .key_done

.key_begin_file_delete:
    call desktop_begin_file_delete
    jmp .key_done

.key_file_action:
    cmp byte [rel desktop_file_action], FILE_ACTION_DELETE
    je .key_file_delete_confirm
    cmp al, 27
    je .key_cancel_file_action
    cmp al, 8
    je .key_file_backspace
    cmp al, 13
    je .key_commit_file_action
    cmp al, 0x20
    jb .key_done
    cmp al, 0x7E
    ja .key_done
    cmp al, '/'
    je .key_done
    cmp al, 0x5C
    je .key_done
    mov ecx, [rel desktop_file_input_length]
    cmp ecx, 15
    jae .key_done
    lea rbx, [rel desktop_file_input]
    mov [rbx + rcx], al
    inc ecx
    mov byte [rbx + rcx], 0
    mov [rel desktop_file_input_length], ecx
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_file_backspace:
    mov ecx, [rel desktop_file_input_length]
    test ecx, ecx
    jz .key_done
    dec ecx
    mov [rel desktop_file_input_length], ecx
    lea rbx, [rel desktop_file_input]
    mov byte [rbx + rcx], 0
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_commit_file_action:
    cmp dword [rel desktop_file_input_length], 0
    je .key_done
    cmp byte [rel desktop_file_action], FILE_ACTION_CREATE
    je .key_commit_file_create
    call desktop_apply_file_rename
    jmp .key_done

.key_commit_file_create:
    call desktop_apply_file_create
    jmp .key_done

.key_file_delete_confirm:
    cmp al, 'y'
    je .key_commit_file_delete
    cmp al, 'n'
    je .key_cancel_file_action
    cmp al, 27
    je .key_cancel_file_action
    jmp .key_done

.key_commit_file_delete:
    call desktop_apply_file_delete
    jmp .key_done

.key_cancel_file_action:
    mov byte [rel desktop_file_action], 0
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_audio:
    cmp al, 27
    je .key_close
    cmp al, 8
    je .key_close
    cmp al, 32
    je .key_stop_sound
    cmp al, 'p'
    je .key_play_current
    cmp al, 's'
    je .key_stop_sound
    jmp .key_done

.key_play_current:
    cmp dword [rel desktop_current_id], 5
    jne .key_play_440
    mov ecx, 880
    jmp .key_play
.key_play_440:
    mov ecx, 440
.key_play:
    call desktop_start_sound
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_stop_sound:
    call desktop_stop_sound
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_video:
    cmp al, 27
    je .key_close
    cmp al, 8
    je .key_close
    cmp al, 32
    jne .key_done
    xor byte [rel desktop_video_paused], 1
    mov byte [rel desktop_redraw_needed], 1
    jmp .key_done

.key_close:
    call desktop_close_active

.key_done:
    pop rbx
    pop rax
    ret


desktop_open_selected_app:
    mov eax, [rel desktop_selection]
    cmp eax, 0
    je .open_files
    cmp eax, 1
    je .open_picture
    cmp eax, 2
    je .open_sound
    cmp eax, 3
    je .open_video
    cmp eax, 4
    je .open_terminal
    cmp eax, 5
    je .open_bsod
    call desktop_enter_terminal
    ret

.open_files:
    mov dword [rel desktop_mode], MODE_FILES
    mov dword [rel desktop_selection], 0
    call desktop_refresh_file_list
    mov byte [rel desktop_redraw_needed], 1
    ret

.open_picture:
    mov eax, 3
    call desktop_open_file_by_id
    ret

.open_sound:
    mov eax, 4
    call desktop_open_file_by_id
    ret

.open_video:
    mov eax, 6
    call desktop_open_file_by_id
    ret

.open_terminal:
    call desktop_enter_terminal
    ret

.open_bsod:
    call bsod_test
    ret


desktop_open_file_by_id:
    push rbx
    push rcx

    mov ebx, eax
    xor ecx, ecx
.find_id:
    cmp ecx, [rel desktop_file_count]
    jae .id_not_found
    mov eax, ecx
    shl rax, 6
    lea rdx, [rel desktop_files]
    cmp ebx, [rdx + rax]
    je .id_found
    inc ecx
    jmp .find_id

.id_found:
    mov [rel desktop_selection], ecx
    call desktop_open_file
    jmp .id_done

.id_not_found:
    mov dword [rel desktop_mode], MODE_FILES
    mov byte [rel desktop_file_error], 1
    mov byte [rel desktop_redraw_needed], 1

.id_done:
    pop rcx
    pop rbx
    ret


desktop_open_file:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi

    cmp byte [rel desktop_tgfs_available], 1
    jne .open_failed

    mov ebx, [rel desktop_selection]
    cmp ebx, [rel desktop_file_count]
    jae .open_failed

    mov eax, ebx
    shl rax, 6
    lea rsi, [rel desktop_files]
    add rsi, rax

    mov eax, [rsi + 0]
    mov [rel desktop_current_id], eax
    mov eax, [rsi + 4]
    mov [rel desktop_current_tags], eax

    lea rdi, [rel desktop_current_name]
    add rsi, 8
    mov ecx, 16
    rep movsb
    mov byte [rel desktop_current_name + 16], 0

    mov eax, [rel desktop_mode]
    mov [rel desktop_return_mode], eax

    mov byte [rel desktop_editor_status], 0
    mov rcx, [rel desktop_tgfs_port]
    mov edx, [rel desktop_current_id]
    mov r8, FILE_LOAD_ADDR
    call tgfs_load_and_map_file
    cmp rax, -1
    je .open_failed

    mov rax, [rel tgfs_last_file_size]
    mov [rel desktop_file_size], rax
    mov byte [rel desktop_file_error], 0

    mov eax, [rel desktop_current_tags]
    test eax, TAG_IMAGE
    jnz .open_image
    test eax, TAG_AUDIO
    jnz .open_audio
    test eax, TAG_VIDEO
    jnz .open_video

    mov dword [rel desktop_mode], MODE_TEXT
    jmp .open_success

.open_image:
    mov dword [rel desktop_mode], MODE_IMAGE
    jmp .open_success

.open_audio:
    mov dword [rel desktop_mode], MODE_AUDIO
    jmp .open_success

.open_video:
    mov dword [rel desktop_mode], MODE_VIDEO
    mov dword [rel desktop_video_frame_index], 0
    mov byte [rel desktop_video_paused], 0
    call lapic_timer_get_ticks
    mov [rel desktop_video_last_tick], rax
    jmp .open_success

.open_failed:
    mov byte [rel desktop_file_error], 1
    mov dword [rel desktop_mode], MODE_FILES

.open_success:
    mov byte [rel desktop_redraw_needed], 1

    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rbx
    ret


desktop_enter_terminal:
    call desktop_stop_sound
    mov dword [rel desktop_mode], MODE_TERMINAL
    call shell_init
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_close_active:
    call desktop_stop_sound
    cmp dword [rel desktop_mode], MODE_EDITOR
    je .close_editor
    cmp dword [rel desktop_mode], MODE_FILES
    je .close_home
    cmp dword [rel desktop_mode], MODE_TERMINAL
    je .close_home

    mov eax, [rel desktop_return_mode]
    mov [rel desktop_mode], eax
    mov dword [rel desktop_selection], 0
    mov byte [rel desktop_redraw_needed], 1
    ret

.close_editor:
    call desktop_cancel_editor
    ret

.close_home:
    mov dword [rel desktop_mode], MODE_HOME
    mov dword [rel desktop_selection], 0
    mov byte [rel desktop_redraw_needed], 1
    ret


desktop_start_sound:
    test ecx, ecx
    jz .sound_done

    call ac97_play_tone
    test eax, eax
    jz .sound_unavailable
    mov byte [rel desktop_sound_playing], 1
    mov byte [rel desktop_sound_error], 0
    jmp .sound_done

.sound_unavailable:
    mov byte [rel desktop_sound_playing], 0
    mov byte [rel desktop_sound_error], 1
.sound_done:
    ret


desktop_stop_sound:
    call ac97_stop
    mov byte [rel desktop_sound_playing], 0
    mov byte [rel desktop_sound_error], 0
    ret
