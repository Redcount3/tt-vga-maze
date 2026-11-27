## How it works

A sync generator counts through the 640 by 480 pixels of each frame at 60 Hz. A maze is drawn on the screen and the player is steered through it with the switches, reaching the finish as fast as possible.

## How to test

Use a 25.175 MHz clock and hold rst_n low for a few cycles, then raise it. The game appears on a monitor connected through a TinyVGA PMOD. Use ui[0] to ui[3] to steer the player.

## External hardware

A TinyVGA PMOD, a VGA monitor, and two buttons or switches on ui[0] and ui[1].
