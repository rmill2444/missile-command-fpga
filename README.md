# Missile Command on the DE1-SoC FPGA

A hardware implementation of a Missile Command-style game in Verilog: VGA output, PS/2 keyboard input, and no processor.

![Gameplay](Gameplay.jpeg)

**Full report (design, results, demo video):** see the [Wiki](https://github.com/rmill2444/missile-command-fpga/wiki).

## Controls

| Action | Keys |
|---|---|
| Move crosshair | Arrow keys or W/A/S/D |
| Start / fire | Space |
| Reset | R |

## How to run

1. Open the project in Quartus Prime (the `.qpf` file).
2. Make sure the top-level entity is `Missile_Command`.
3. Compile the project.
4. Program the DE1-SoC with the `.sof` file (Tools, then Programmer).
5. Connect a VGA monitor and a PS/2 keyboard.

## Files

- `Missile_Command.v`: complete design (top level, `ps2_keyboard`, `enemy`, `in_circle`, `text_line`)
- `*.qsf`: pin assignments for the board
- `images/`: screenshots used in the wiki

## Authors

Reid Miller
