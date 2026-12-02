.386
.model flat, stdcall
option casemap:none

GetStdHandle    PROTO :DWORD
ReadConsoleW    PROTO :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
WriteConsoleW   PROTO :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
lstrlenW        PROTO :DWORD
BCryptGenRandom PROTO :DWORD, :DWORD, :DWORD, :DWORD
ExitProcess     PROTO :DWORD

includelib kernel32.lib
includelib bcrypt.lib

STD_INPUT_HANDLE  EQU -10
STD_OUTPUT_HANDLE EQU -11
SYSTEM_RNG        EQU 2
INPUT_CAP         EQU 256

INPUT_ERROR  EQU -1
BAD_INPUT    EQU -2
OUT_OF_RANGE EQU -3
QUIT_GAME    EQU 0

QUIT_FIRST  EQU 0D3ECh
QUIT_SECOND EQU 0AE30h

.const
promptMsg   DW 0BC88h,0C9F8h,' ',0C2DCh,0B3C4h,' ','-',' ',0C22Bh,0C790h,' ','<',0
rangeSep    DW '~',0
promptEnd   DW '>',' ',0B610h,0B294h,' ',QUIT_FIRST,QUIT_SECOND,':',' ',0

upMsg       DW 'u','p',02191h,13,10,0
downMsg     DW 'd','o','w','n',02193h,13,10,0
rangeMsg    DW 0C785h,0B825h,0D55Ch,' ',0C22Bh,0C790h,0AC00h,' ',0BC94h,0C704h,0B97Ch,' '
            DW 0BC97h,0C5B4h,0B0ACh,0C2B5h,0B2C8h,0B2E4h,'.',' ','(','1','~','1','0','0',')',13,10,0
invalidMsg  DW 0C798h,0BABBh,0B41Ch,' ',0C785h,0B825h,0C785h,0B2C8h,0B2E4h,'.',13,10,0
winMsg      DW 0C815h,0B2F5h,0C785h,0B2C8h,0B2E4h,'!',' ',0C815h,0B2F5h,':',' ',0
quitMsg     DW QUIT_FIRST,QUIT_SECOND,0D588h,0C2B5h,0B2C8h,0B2E4h,'.',' ',0C815h,0B2F5h,':',' ',0
totalMsg    DW 0CD1Dh,' ',0C2DCh,0B3C4h,' ',0D69Fh,0C218h,':',' ',0
unitMsg     DW 0D68Ch,13,10,0
newlineMsg  DW 13,10,0
randomMsg   DW 0B09Ch,0C218h,0B97Ch,' ',0C0DDh,0C131h,0D558h,0C9C0h,' ',0BABBh,0D588h
            DW 0C2B5h,0B2C8h,0B2E4h,'.',13,10,0
inputMsg    DW 0C785h,0B825h,0C744h,' ',0C77Dh,0C744h,' ',0C218h,' ',0C5C6h,0C5B4h,' '
            DW 0C885h,0B8CCh,0D569h,0B2C8h,0B2E4h,'.',13,10,0

.data
attempts  DWORD 0
rangeLow  DWORD 1
rangeHigh DWORD 100
inputPos  DWORD 0
inputLen  DWORD 0

.data?
hInput      DWORD ?
hOutput     DWORD ?
answer      DWORD ?
randomByte  BYTE ?
inputBuf    WORD INPUT_CAP DUP (?)
decimalBuf  WORD 11 DUP (?)

.code

PrintZ PROC pText:DWORD
    INVOKE lstrlenW, pText
    INVOKE WriteConsoleW, hOutput, pText, eax, 0, 0
    ret
PrintZ ENDP

PrintUInt PROC USES ebx, value:DWORD
    mov eax, value
    mov ebx, 10
    lea ecx, [decimalBuf + 20]
    mov WORD PTR [ecx], 0

MakeDigit:
    xor edx, edx
    div ebx
    add edx, '0'
    sub ecx, 2
    mov WORD PTR [ecx], dx
    test eax, eax
    jnz MakeDigit

    INVOKE PrintZ, ecx
    ret
PrintUInt ENDP

NextChar PROC
GetChar:
    mov ecx, inputPos
    cmp ecx, inputLen
    jb HaveChar

    INVOKE ReadConsoleW, hInput, OFFSET inputBuf, INPUT_CAP, OFFSET inputLen, 0
    test eax, eax
    jz ReadFailed
    cmp inputLen, 0
    je ReadFailed
    mov inputPos, 0
    xor ecx, ecx

HaveChar:
    movzx eax, WORD PTR [inputBuf + ecx*2]
    inc inputPos
    cmp eax, 13
    je GetChar
    ret

ReadFailed:
    mov eax, INPUT_ERROR
    ret
NextChar ENDP

ReadGuess PROC USES esi edi
    xor esi, esi
    xor edi, edi
    call NextChar

    cmp eax, QUIT_FIRST
    jne SkipLeading
    call NextChar
    cmp eax, QUIT_SECOND
    jne BadTail
    call NextChar
    cmp eax, 10
    jne BadTail
    mov eax, QUIT_GAME
    ret

SkipLeading:
    cmp eax, ' '
    je ReadLeading
    cmp eax, 9
    jne CheckSign

ReadLeading:
    call NextChar
    jmp SkipLeading

CheckSign:
    cmp eax, '-'
    jne CheckPlus
    mov edi, 1
    jmp AfterSign

CheckPlus:
    cmp eax, '+'
    jne ParseDigit

AfterSign:
    call NextChar

ParseDigit:
    cmp eax, '0'
    jb BadTail
    cmp eax, '9'
    ja BadTail

    cmp esi, 100
    ja ReadMore
    sub eax, '0'
    imul esi, esi, 10
    add esi, eax

ReadMore:
    call NextChar
    cmp eax, 10
    jne ParseDigit

    test edi, edi
    jnz RangeError
    cmp esi, 1
    jb RangeError
    cmp esi, 100
    ja RangeError
    mov eax, esi
    ret

RangeError:
    mov eax, OUT_OF_RANGE
    ret

BadTail:
    cmp eax, INPUT_ERROR
    je ReturnGuess
    cmp eax, 10
    je InvalidLine
    call NextChar
    jmp BadTail

InvalidLine:
    mov eax, BAD_INPUT

ReturnGuess:
    ret
ReadGuess ENDP

StartGame PROC
    INVOKE GetStdHandle, STD_INPUT_HANDLE
    mov hInput, eax
    INVOKE GetStdHandle, STD_OUTPUT_HANDLE
    mov hOutput, eax

PickAnswer:
    INVOKE BCryptGenRandom, 0, OFFSET randomByte, 1, SYSTEM_RNG
    test eax, eax
    jnz RandomFailed

    movzx eax, randomByte
    cmp eax, 200
    jae PickAnswer
    xor edx, edx
    mov ecx, 100
    div ecx
    inc edx
    mov answer, edx

AskAgain:
    mov eax, attempts
    inc eax
    INVOKE PrintUInt, eax
    INVOKE PrintZ, OFFSET promptMsg
    INVOKE PrintUInt, rangeLow
    INVOKE PrintZ, OFFSET rangeSep
    INVOKE PrintUInt, rangeHigh
    INVOKE PrintZ, OFFSET promptEnd

    call ReadGuess
    cmp eax, QUIT_GAME
    je GiveUp
    cmp eax, BAD_INPUT
    je InvalidGuess
    cmp eax, OUT_OF_RANGE
    je OutOfRangeGuess
    cmp eax, INPUT_ERROR
    je InputFailed

    inc attempts
    cmp eax, answer
    jb GuessLow
    ja GuessHigh

    INVOKE PrintZ, OFFSET winMsg
    jmp ShowAnswer

GuessLow:
    cmp eax, rangeLow
    jb ShowUp
    lea edx, [eax + 1]
    mov rangeLow, edx

ShowUp:
    INVOKE PrintZ, OFFSET upMsg
    jmp AskAgain

GuessHigh:
    cmp eax, rangeHigh
    ja ShowDown
    lea edx, [eax - 1]
    mov rangeHigh, edx

ShowDown:
    INVOKE PrintZ, OFFSET downMsg
    jmp AskAgain

InvalidGuess:
    INVOKE PrintZ, OFFSET invalidMsg
    jmp AskAgain

OutOfRangeGuess:
    INVOKE PrintZ, OFFSET rangeMsg
    jmp AskAgain

GiveUp:
    INVOKE PrintZ, OFFSET quitMsg

ShowAnswer:
    INVOKE PrintUInt, answer
    INVOKE PrintZ, OFFSET newlineMsg
    INVOKE PrintZ, OFFSET totalMsg
    INVOKE PrintUInt, attempts
    INVOKE PrintZ, OFFSET unitMsg
    INVOKE ExitProcess, 0

RandomFailed:
    INVOKE PrintZ, OFFSET randomMsg
    INVOKE ExitProcess, 1

InputFailed:
    INVOKE PrintZ, OFFSET inputMsg
    INVOKE ExitProcess, 1
StartGame ENDP

END StartGame