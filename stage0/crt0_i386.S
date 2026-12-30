/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * tiny crt0 for i386 linux, gets linked into tcc-i386 (see build_pnut.kaem)
 * provides few raw syscalls that the portable libc needs, plus c-style entry point for programs.
 */

.text
.globl _start
/* kernel jumps here. the stack has argc, then argv[], NULL, envp[], NULL */
_start:
    xorl %ebp, %ebp
    popl %eax                   /* argc */
    movl %esp, %ebx             /* argv */
    leal 4(%ebx,%eax,4), %ecx   /* envp, right after argv's NULL */
    /* main(argc, argv, envp), args get pushed in reverse */
    pushl %ecx
    pushl %ebx
    pushl %eax
    call main
    /* exit(whatever main returned) */
    addl $12, %esp
    pushl %eax
    call exit
1:
    jmp 1b

/* never returns, loop is just in case */
.globl exit
exit:
    movl 4(%esp), %ebx
    movl $1, %eax
    int $0x80
1:
    jmp 1b

/*
 * syscall wrappers, all the same style. C passes args on the stack, but the
 * kernel wants ebx, ecx, edx with the syscall number in eax.
 * ebx is callee-saved
 */
.globl read
read:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl 16(%esp), %edx
    movl $3, %eax
    int $0x80
    popl %ebx
    ret

.globl write
write:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl 16(%esp), %edx
    movl $4, %eax
    int $0x80
    popl %ebx
    ret

.globl open
open:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl 16(%esp), %edx
    movl $5, %eax
    int $0x80
    popl %ebx
    ret

.globl close
close:
    pushl %ebx
    movl 8(%esp), %ebx
    movl $6, %eax
    int $0x80
    popl %ebx
    ret

.globl lseek
lseek:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl 16(%esp), %edx
    movl $19, %eax
    int $0x80
    popl %ebx
    ret

.globl access
access:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl $33, %eax
    int $0x80
    popl %ebx
    ret

/* the raw syscall returns a length, not a pointer like the libc getcwd */
.globl _getcwd
_getcwd:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl $183, %eax
    int $0x80
    popl %ebx
    ret

.globl mkdir
mkdir:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl $39, %eax
    int $0x80
    popl %ebx
    ret

.globl unlink
unlink:
    pushl %ebx
    movl 8(%esp), %ebx
    movl $10, %eax
    int $0x80
    popl %ebx
    ret

.globl chmod
chmod:
    pushl %ebx
    movl 8(%esp), %ebx
    movl 12(%esp), %ecx
    movl $15, %eax
    int $0x80
    popl %ebx
    ret
