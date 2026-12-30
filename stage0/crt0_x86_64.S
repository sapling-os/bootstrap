/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * tiny crt0 for x86_64 linux, gets linked into tccpe (see build_budboot.kaem)
 * provides few raw syscalls that the portable libc needs, plus c-style entry point for programs.
 */

.text
.globl _start
/* kernel jumps here. the stack has argc, then argv[] */
_start:
    mov (%rsp), %rdi    /* argc */
    lea 8(%rsp), %rsi   /* argv */
    and $-16, %rsp      /* abi wants the stack 16 byte aligned */
    call main
    /* exit(whatever main returned) */
    mov %eax, %edi
    call exit

/* never returns, loop is just in case */
.globl exit
exit:
    mov $60, %eax
    syscall
1:
    jmp 1b

/*
 * syscall wrappers, all the same style. C and the kernel both use rdi, rsi, rdx
 * for the first 3 args, so only the syscall number in eax needs to be set.
 */
.globl read
read:
    mov $0, %eax
    syscall
    ret

.globl write
write:
    mov $1, %eax
    syscall
    ret

.globl open
open:
    mov $2, %eax
    syscall
    ret

.globl close
close:
    mov $3, %eax
    syscall
    ret

.globl lseek
lseek:
    mov $8, %eax
    syscall
    ret

.globl access
access:
    mov $21, %eax
    syscall
    ret

/* the raw syscall returns a length, not a pointer like the libc getcwd */
.globl _getcwd
_getcwd:
    mov $79, %eax
    syscall
    ret

.globl mkdir
mkdir:
    mov $83, %eax
    syscall
    ret

.globl unlink
unlink:
    mov $87, %eax
    syscall
    ret

.globl chmod
chmod:
    mov $90, %eax
    syscall
    ret
