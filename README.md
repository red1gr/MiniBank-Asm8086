# 8086 Assembly Mini Bank System

[![GitHub issues](https://img.shields.io/github/issues/red1gr/mini-bank-asm8086?style=for-the-badge)](https://github.com/red1gr/mini-bank-asm8086/issues)
[![GitHub license](https://img.shields.io/github/license/red1gr/mini-bank-asm8086?style=for-the-badge)](LICENSE)

A pure 16-bit **8086 Assembly** banking console application for DOS. It demonstrates real-mode memory segmentation, DOS interrupts (`INT 21h`), buffered numeric input parsing, unsigned 16-bit arithmetic with overflow/overdraft checks, and modular procedures.

## Features

- **Balance Inquiry** — View the current unsigned 16-bit balance (`0`–`65535`, initialized to `1000`).
- **Interactive Deposits** — Enter any integer amount from `1` to `65535`, with full validation and unsigned overflow protection.
- **Interactive Withdrawals** — Enter any integer amount from `1` to `65535`, with unsigned balance checking (`JB`) so balances above `32767` are handled properly.
- **Session Summary** — View initial balance, current balance, number of deposits, number of withdrawals, and the last operation (counters saturate safely at `65535`).
- **Input Validation** — Rejects empty input, non-digit characters, zero amounts, amounts above `65535`, and invalid menu choices with clear messages.
- **Clean DOS Exit** — Terminates via `INT 21h / AX=4C00h` with exit code `0`.

## Tech Stack

- **Language:** Pure 8086 Assembly (no 186+/386+ instructions)
- **Target:** 16-bit DOS (real mode)
- **Compatible Assemblers:** MASM, TASM, JWasm, or emu8086
- **Recommended Emulator:** [DOSBox](https://www.dosbox.com/)

## Getting Started

### Prerequisites

- An 8086-compatible assembler (`masm` + `link`, `tasm` + `tlink`, or [emu8086](https://emu8086-microprocessor-emulator.en.softonic.com/))
- [DOSBox](https://www.dosbox.com/) (for running on modern operating systems)

### Build & Run (DOSBox + MASM)

1. **Clone the repository:**
   ```bash
   git clone https://github.com/red1gr/mini-bank-asm8086.git
   cd mini-bank-asm8086
   ```

2. **Mount the folder in DOSBox:**
   ```dos
   REM Replace C:\path\to\mini-bank-asm8086 with your actual path
   mount c C:\path\to\mini-bank-asm8086
   c:
   ```

3. **Assemble and link `bank.asm`:**
   ```dos
   masm bank.asm;
   link bank.obj;
   ```
   *(With TASM, use `tasm bank.asm` followed by `tlink bank.obj`.)*

4. **Run the program:**
   ```dos
   bank.exe
   ```

## Usage

The console interface is in French. Launching `bank.exe` displays:

```text
========= BANQUE =========
1. Afficher solde
2. Depot
3. Retrait
4. Resume des operations
5. Quitter
==========================
Choix:
```

Type the option number, then press Enter.

| Option | Label | Action |
|---|---|---|
| `1` | `Afficher solde` | Display the current account balance |
| `2` | `Depot` | Prompt for an amount (`1`–`65535`) and add it to the balance |
| `3` | `Retrait` | Prompt for an amount (`1`–`65535`) and subtract it if funds are sufficient |
| `4` | `Resume des operations` | Show initial balance, current balance, deposit/withdrawal counts, and last operation |
| `5` | `Quitter` | Exit the program cleanly (`AL = 0`) |

## Project Structure

```text
mini-bank-asm8086/
├── .gitignore    # Ignores DOS build artifacts (*.obj, *.exe, *.map, etc.)
├── LICENSE       # Apache License 2.0
├── README.md     # Project documentation
└── bank.asm      # Pure 8086 DOS Assembly source code
```

## Code Highlights

`bank.asm` defines three explicit segments:

- `STACK_SEG SEGMENT STACK` — 256-byte stack (`DW 128 DUP(?)`) so `LINK` produces a clean executable with no missing-stack warning.
- `DATA SEGMENT` — Stores `SOLDE`, `NB_DEPOTS`, `NB_RETRAITS`, `DERNIERE_OP`, `TYPE_DERN`, the DOS buffered input block (`BUF_MAX`, `BUF_LEN`, `BUF_DATA`), and ASCII-safe console strings.
- `CODE SEGMENT` — Contains the `DEBUT` entry point, `MENU` dispatch loop, and modular procedures:

| Procedure | Responsibility |
|---|---|
| `AFFICHER_CHAINE` | Prints a `$`-terminated string at `DS:DX` (`INT 21h / AH=09h`), preserving `AX` |
| `AFFICHER_NOMBRE` | Prints an unsigned 16-bit integer in `AX` (`0`–`65535`) using repeated division by `10` and the stack |
| `LIRE_MONTANT` | Reads a line via `INT 21h / AH=0Ah`, parses ASCII digits to unsigned 16-bit in `AX`, checks `MUL`/`ADD` overflow, rejects empty/`0`/non-digit input, and signals status via `CF` |
| `AFFICHER_SOLDE` | Displays the current balance |
| `EFFECTUER_DEPOT` | Validates input and adds to `SOLDE` with carry (`JC`) overflow detection |
| `EFFECTUER_RETRAIT` | Validates input and subtracts from `SOLDE` using unsigned comparison (`JB`) |
| `AFFICHER_RESUME` | Prints initial/current balance, operation counts, and last successful operation |

### Edge Cases Handled

- Empty input (pressing Enter immediately) → rejected
- Non-digit characters (e.g., `-100`, `12a`, spaces) → rejected
- Zero amount (`0`, `00000`) → rejected
- Leading zeros (e.g., `00050`) → parsed cleanly as `50`
- Values above `65535` (e.g., `65536`, `70000`, `99999`) → rejected without wraparound
- Deposits that would exceed `65535` → rejected, balance unchanged
- Withdrawals from balances above `32767` (e.g., `40000 - 1000`) → succeed properly via unsigned `JB`
- Invalid menu choices → prints an error message instead of silently looping
- Operation counters (`NB_DEPOTS`, `NB_RETRAITS`) → capped at `65535` to avoid wrapping to `0`

## Contributing

Issues and pull requests are welcome! Open an issue if you spot a bug on a specific assembler or DOS emulator.

## License

Licensed under the [Apache License 2.0](LICENSE).

## Support & Contact

- **Issues:** [GitHub Issues](https://github.com/red1gr/mini-bank-asm8086/issues)
- **Contact:** [mail@red1gr.dev](mailto:mail@red1gr.dev)
