; ============================================================================
; Mini Bank System - 8086 DOS Assembly (MASM / TASM / emu8086 compatible)
; ============================================================================
; Features:
;   1. Display current balance (unsigned 16-bit: 0 - 65535)
;   2. Deposit a user-entered amount (with overflow check)
;   3. Withdraw a user-entered amount (with unsigned overdraft check)
;   4. Display session summary (initial/current balance, op counts, last op)
;   5. Exit cleanly with DOS return code 0
;
; Build & run (DOSBox + MASM):
;   masm bank.asm;
;   link bank.obj;
;   bank.exe
; ============================================================================

SOLDE_INITIAL EQU 1000
TYPE_AUCUNE   EQU 0
TYPE_DEPOT    EQU 1
TYPE_RETRAIT  EQU 2

; ----------------------------------------------------------------------------
; Stack Segment (256 bytes)
; ----------------------------------------------------------------------------
STACK_SEG SEGMENT STACK
    DW 128 DUP(?)
STACK_SEG ENDS

; ----------------------------------------------------------------------------
; Data Segment
; ----------------------------------------------------------------------------
DATA SEGMENT
    SOLDE        DW SOLDE_INITIAL
    NB_DEPOTS    DW 0
    NB_RETRAITS  DW 0
    DERNIERE_OP  DW 0
    TYPE_DERN    DB TYPE_AUCUNE

    ; DOS buffered input (INT 21h, AH=0Ah)
    ; Max 5 digits (65535) + carriage return
    BUF_MAX      DB 6
    BUF_LEN      DB ?
    BUF_DATA     DB 6 DUP(?)

    ; Menu choice line: room for one extra character to detect long input
    CHOIX_MAX    DB 3
    CHOIX_LEN    DB ?
    CHOIX_DATA   DB 3 DUP(?)

    MSG_NEWLINE      DB 13,10,"$"

    MSG_MENU         DB 13,10
                     DB "========= BANQUE =========",13,10
                     DB "1. Afficher solde",13,10
                     DB "2. Depot",13,10
                     DB "3. Retrait",13,10
                     DB "4. Resume des operations",13,10
                     DB "5. Quitter",13,10
                     DB "==========================",13,10
                     DB "Choix: $"

    MSG_SOLDE        DB 13,10,"Votre solde est: $"
    MSG_MONTANT      DB 13,10,"Entrez le montant (1-65535): $"
    MSG_OK           DB "Operation reussie.$"
    MSG_ERR_SOLDE    DB "Erreur: solde insuffisant.$"
    MSG_ERR_INVALIDE DB "Erreur: montant invalide (entrez 1 a 65535).$"
    MSG_ERR_OVERFLOW DB "Erreur: depassement de capacite (solde max 65535).$"
    MSG_ERR_CHOIX    DB 13,10,"Choix invalide. Entrez 1, 2, 3, 4 ou 5.$"
    MSG_BYE          DB 13,10,"Au revoir.$"

    MSG_RES_TITRE    DB 13,10,"----- RESUME -----$"
    MSG_RES_INIT     DB 13,10,"Solde initial : $"
    MSG_RES_ACTUEL   DB 13,10,"Solde actuel  : $"
    MSG_RES_DEPOTS   DB 13,10,"Nb depots     : $"
    MSG_RES_RETRAITS DB 13,10,"Nb retraits   : $"
    MSG_RES_DERN     DB 13,10,"Derniere op   : $"
    MSG_RES_AUCUNE   DB "Aucune$"
    MSG_RES_PLUS     DB "Depot +$"
    MSG_RES_MOINS    DB "Retrait -$"
DATA ENDS

; ----------------------------------------------------------------------------
; Code Segment
; ----------------------------------------------------------------------------
CODE SEGMENT
ASSUME CS:CODE, DS:DATA, SS:STACK_SEG

DEBUT:
    ; Initialize DS to point to DATA segment
    MOV AX, DATA
    MOV DS, AX

MENU:
    LEA DX, MSG_MENU
    CALL AFFICHER_CHAINE

    ; Read a whole line so that Enter is not left for the next prompt
    LEA DX, CHOIX_MAX
    MOV AH, 0Ah
    INT 21h
    LEA DX, MSG_NEWLINE
    CALL AFFICHER_CHAINE

    ; The choice must be exactly one character
    CMP CHOIX_LEN, 1
    JNE CHOIX_INVALIDE
    MOV AL, CHOIX_DATA

    CMP AL, '1'
    JE DO_SOLDE
    CMP AL, '2'
    JE DO_DEPOT
    CMP AL, '3'
    JE DO_RETRAIT
    CMP AL, '4'
    JE DO_RESUME
    CMP AL, '5'
    JE QUITTER

CHOIX_INVALIDE:
    LEA DX, MSG_ERR_CHOIX
    CALL AFFICHER_CHAINE
    JMP MENU

DO_SOLDE:
    CALL AFFICHER_SOLDE
    JMP MENU

DO_DEPOT:
    CALL EFFECTUER_DEPOT
    JMP MENU

DO_RETRAIT:
    CALL EFFECTUER_RETRAIT
    JMP MENU

DO_RESUME:
    CALL AFFICHER_RESUME
    JMP MENU

QUITTER:
    LEA DX, MSG_BYE
    CALL AFFICHER_CHAINE
    MOV AX, 4C00h
    INT 21h

; ----------------------------------------------------------------------------
; AFFICHER_CHAINE
; Prints a '$' terminated string at DS:DX.
; Preserves: AX
; ----------------------------------------------------------------------------
AFFICHER_CHAINE PROC
    PUSH AX
    MOV AH, 09h
    INT 21h
    POP AX
    RET
AFFICHER_CHAINE ENDP

; ----------------------------------------------------------------------------
; AFFICHER_NOMBRE
; Prints unsigned 16-bit integer in AX (0..65535) in decimal.
; Preserves: AX, BX, CX, DX
; ----------------------------------------------------------------------------
AFFICHER_NOMBRE PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    MOV BX, 10
    XOR CX, CX              ; Digit count

CONV_DIV:
    XOR DX, DX              ; Clear DX for 32/16 unsigned DIV
    DIV BX                  ; AX = quotient, DX = remainder (0..9)
    PUSH DX
    INC CX
    TEST AX, AX
    JNZ CONV_DIV

CONV_OUT:
    POP DX
    ADD DL, '0'             ; Convert digit to ASCII
    MOV AH, 02h
    INT 21h
    LOOP CONV_OUT

    POP DX
    POP CX
    POP BX
    POP AX
    RET
AFFICHER_NOMBRE ENDP

; ----------------------------------------------------------------------------
; LIRE_MONTANT
; Reads a decimal amount from stdin using DOS buffered input (INT 21h, AH=0Ah).
; Output:
;   CF = 0, AX = amount (1..65535) on success
;   CF = 1, AX = 0 on invalid input (empty, non-digit, zero, or overflow)
; Preserves: BX, CX, DX, SI, DI
; ----------------------------------------------------------------------------
LIRE_MONTANT PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI

    ; Read buffered line into BUF_DATA
    LEA DX, BUF_MAX
    MOV AH, 0Ah
    INT 21h

    ; Move to next line after Enter
    LEA DX, MSG_NEWLINE
    CALL AFFICHER_CHAINE

    ; Reject empty input
    MOV CL, BUF_LEN
    CMP CL, 0
    JE LIRE_ERR

    XOR CH, CH              ; CX = number of characters typed
    LEA SI, BUF_DATA
    XOR AX, AX              ; Accumulator = 0
    MOV BX, 10              ; Base 10

LIRE_LOOP:
    MOV DL, [SI]
    CMP DL, '0'
    JB LIRE_ERR
    CMP DL, '9'
    JA LIRE_ERR

    SUB DL, '0'             ; Convert ASCII digit -> 0..9
    XOR DH, DH
    MOV DI, DX              ; Save digit in DI

    MUL BX                  ; DX:AX = AX * 10
    TEST DX, DX             ; Overflow if high word != 0
    JNZ LIRE_ERR

    ADD AX, DI              ; AX = AX * 10 + digit
    JC LIRE_ERR             ; Overflow if sum > 65535

    INC SI
    LOOP LIRE_LOOP

    ; Reject zero amount
    TEST AX, AX
    JZ LIRE_ERR

    CLC                     ; Success: CF = 0, AX = value
    JMP LIRE_FIN

LIRE_ERR:
    XOR AX, AX
    STC                     ; Failure: CF = 1

LIRE_FIN:
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    RET
LIRE_MONTANT ENDP

; ----------------------------------------------------------------------------
; AFFICHER_SOLDE
; Displays the current balance.
; ----------------------------------------------------------------------------
AFFICHER_SOLDE PROC
    LEA DX, MSG_SOLDE
    CALL AFFICHER_CHAINE

    MOV AX, SOLDE
    CALL AFFICHER_NOMBRE
    RET
AFFICHER_SOLDE ENDP

; ----------------------------------------------------------------------------
; EFFECTUER_DEPOT
; Prompts for an amount, validates it, and adds it to SOLDE if it fits in 16 bits.
; ----------------------------------------------------------------------------
EFFECTUER_DEPOT PROC
    LEA DX, MSG_MONTANT
    CALL AFFICHER_CHAINE

    CALL LIRE_MONTANT
    JC DEPOT_INVALIDE

    MOV BX, AX              ; Keep entered amount in BX
    ADD AX, SOLDE           ; Unsigned addition: new balance in AX
    JC DEPOT_OVERFLOW

    MOV SOLDE, AX
    MOV DERNIERE_OP, BX
    MOV TYPE_DERN, TYPE_DEPOT

    ; Increment deposit counter without wrapping past 65535
    CMP NB_DEPOTS, 0FFFFh
    JE DEPOT_OK
    INC NB_DEPOTS

DEPOT_OK:
    LEA DX, MSG_OK
    CALL AFFICHER_CHAINE
    RET

DEPOT_INVALIDE:
    LEA DX, MSG_ERR_INVALIDE
    CALL AFFICHER_CHAINE
    RET

DEPOT_OVERFLOW:
    LEA DX, MSG_ERR_OVERFLOW
    CALL AFFICHER_CHAINE
    RET
EFFECTUER_DEPOT ENDP

; ----------------------------------------------------------------------------
; EFFECTUER_RETRAIT
; Prompts for an amount, validates it, and subtracts from SOLDE (unsigned check).
; ----------------------------------------------------------------------------
EFFECTUER_RETRAIT PROC
    LEA DX, MSG_MONTANT
    CALL AFFICHER_CHAINE

    CALL LIRE_MONTANT
    JC RET_INVALIDE

    MOV BX, AX              ; Keep entered amount in BX
    MOV AX, SOLDE
    CMP AX, BX              ; Unsigned compare: SOLDE vs amount
    JB RET_INSUFFISANT

    SUB AX, BX
    MOV SOLDE, AX
    MOV DERNIERE_OP, BX
    MOV TYPE_DERN, TYPE_RETRAIT

    ; Increment withdrawal counter without wrapping past 65535
    CMP NB_RETRAITS, 0FFFFh
    JE RET_OK
    INC NB_RETRAITS

RET_OK:
    LEA DX, MSG_OK
    CALL AFFICHER_CHAINE
    RET

RET_INVALIDE:
    LEA DX, MSG_ERR_INVALIDE
    CALL AFFICHER_CHAINE
    RET

RET_INSUFFISANT:
    LEA DX, MSG_ERR_SOLDE
    CALL AFFICHER_CHAINE
    RET
EFFECTUER_RETRAIT ENDP

; ----------------------------------------------------------------------------
; AFFICHER_RESUME
; Displays initial balance, current balance, operation counts, and last op.
; ----------------------------------------------------------------------------
AFFICHER_RESUME PROC
    LEA DX, MSG_RES_TITRE
    CALL AFFICHER_CHAINE

    LEA DX, MSG_RES_INIT
    CALL AFFICHER_CHAINE
    MOV AX, SOLDE_INITIAL
    CALL AFFICHER_NOMBRE

    LEA DX, MSG_RES_ACTUEL
    CALL AFFICHER_CHAINE
    MOV AX, SOLDE
    CALL AFFICHER_NOMBRE

    LEA DX, MSG_RES_DEPOTS
    CALL AFFICHER_CHAINE
    MOV AX, NB_DEPOTS
    CALL AFFICHER_NOMBRE

    LEA DX, MSG_RES_RETRAITS
    CALL AFFICHER_CHAINE
    MOV AX, NB_RETRAITS
    CALL AFFICHER_NOMBRE

    LEA DX, MSG_RES_DERN
    CALL AFFICHER_CHAINE

    CMP TYPE_DERN, TYPE_DEPOT
    JE RES_DERN_DEPOT
    CMP TYPE_DERN, TYPE_RETRAIT
    JE RES_DERN_RETRAIT

    LEA DX, MSG_RES_AUCUNE
    CALL AFFICHER_CHAINE
    RET

RES_DERN_DEPOT:
    LEA DX, MSG_RES_PLUS
    CALL AFFICHER_CHAINE
    MOV AX, DERNIERE_OP
    CALL AFFICHER_NOMBRE
    RET

RES_DERN_RETRAIT:
    LEA DX, MSG_RES_MOINS
    CALL AFFICHER_CHAINE
    MOV AX, DERNIERE_OP
    CALL AFFICHER_NOMBRE
    RET
AFFICHER_RESUME ENDP

CODE ENDS
END DEBUT
