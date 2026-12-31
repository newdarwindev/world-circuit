# Windowball board reader

The reader covers Classic Match versus CPU, Classic Match local two-player, and World Circuit (including the same circuit rules used by the hosted side-rally route). It reads the current ball, paddles, score-relevant goal edges, and current circuit windows from existing state. The board uses the actual 1200×420 canvas coordinate system. Circuit top/bottom walls leave the current openings clear; the Classic x=400/800 dividers are emitted as rails because the ball crosses them.

One ordinary way to move the stage contents is to start a Classic Match and move Cat with W/S. Expected readout: the Cat paddle and actor move together; Owl's paddle follows the CPU in solo or moves from arrow keys in local two-player; the ball tracks the original rally.

The reader omits venue background art, score text, power/rebound glows, and ball trails. Circuit portal geometry follows the active venue and blink block only. It is a readout and does not change the rules or simulation.
