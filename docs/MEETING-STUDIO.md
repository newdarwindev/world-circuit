# Meeting Studio R2

Start with **Meeting 04**. Lion remembers two colors on the board. Eagle says he approved amber. Your first job is to find out how much the turn log can prove.

## Open the studio

Use Godot 4.5.1 from the repository root. If Godot is outside your path, set `GODOT_BIN` to its executable first. Import once on a fresh checkout.

```sh
export GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
"$GODOT_BIN" --headless --path native/project --import
sh native/launch/Play.command --meeting
```

The fictional interview, board review and Zoo Shift rehearsal need no microphone, account or private library. Use **Scenes** to switch activities, **Cameras** to check the receiver’s view and **Controls → Character voices** for spoken dialogue.

## Direct the first take

1. Choose **Cue Lion**, then **Next turn** for Eagle’s reply. **Find the log** opens the review. You can also jump there with **Scenes → Director’s Cut**.
2. Choose **Join the call → Ask Eagle → Close turn 1 → Inspect turn log**. The log confirms the amber choice. Two later views leave the action count unknown. Choose **Submit the question**, then **Continue rehearsal**.
3. **Open two feeds**. Once both pictures appear, choose **Close A**. Watch Eagle move before choosing **B kept moving**. Use **Show screen → Pass the Deck → Wave back**. Let each gesture finish.
4. Choose **Compare A and B → Frame the labeled copy → Show printout**. Check the departure row, choose **Read 18:40 aloud**, then select the matching caption and **Keep the verified fact**.
5. Choose **Write on iPad → Show iPad**, then **Count beads** or **Continue quietly**. **Bow together** finishes the take. Revisit it under **Scenes → Screening room → Play last take**.

![Ganesha draws an arrow beside the letter A on the tablet. A smaller live view shows the same strokes from the receiver’s seat.](images/studio-r2/ink.jpg)

*Field notes. Watch the stylus in the main view and check what Eagle can see in the recipient view.*

## Share the controls

Choose **Scenes → Zoo Shift → Rehearse → Signal Jam**. Memorize Fox’s signs and choose **Hide & pass**. The receiver selects **I have the Deck** and repeats the sequence. Practice scores and receipts stay out of your saved progress. For two players, use **Controls → Players → Two players**.

For live play, prepare the [browser bridge](../README.md#run-the-studio-from-source) with Node.js 20+, Playwright Core and local Chrome or Chromium. Choose **Scenes → Open studio**, then **Scenes → Projection desk**. Use **Next game** to find **Director’s Cut**, select **Play live** and tap **Start scene**. Choose **Pass game**. Play pauses in transit. When the device lands, switch to **3D board** and tap the picture to take control.

![Eagle holds the handheld beside Lion. The wall, handheld and recipient view show the same two performers and gesture controls.](images/studio-r2/receive.jpg)

*After the pass, Eagle holds the same running game. Choose **Game keys** to steer or **Original view** to return to the browser picture.*

The [projection desk guide](PROJECTION-DESK.md) covers Monster Mimic, two-seat Window Ball, silent film and replaying a public take on the tablet.

## Try the local Gnus exercise

The five fictional messages ship with the project. Opening them requires Python 3, GNU Emacs and the owner’s separately supplied [Gnus Fleet Workbench](../native/partners/gnus/README.md) 0.7.0-preview.2 package.

Choose **Scenes → Interviews & mail → Gnus rehearsal → Eagle / Lion**. Select **Pass tablet**. Lion uses **Open next** for each of the three messages, then **Confirm locally**. Wait for the receipt check and choose **Return tablet → Finish exercise**. Delivery stays off.

![The Gnus reader shows Lion’s second message in Relay the offline result, with two of three opened and one left.](images/studio-r2/desk.jpg)

*Paper Bay goes on air. This thread has its own boarding and departure times. Read the message before confirming.*

## Other local options

- **Scenes → Interviews & mail → Cue practice → Two roles** lets you cue and accept each fictional line. **Long practice** and **One question** require the owner’s reviewed [Roleplay Desk](../native/partners/roleplay/README.md) takes. **Fleet Workbench** uses reviewed local excerpts. Private sessions stay out of public replays.
- **Scenes → Stean** requires the owner’s [Paper Bay player](../native/partners/stean/README.md) and local browser setup. Try **Preview → Accept → Reject R19 → Discard → Restore**. Look for R17 again and check **Receipts**.
- **Controls → Voice and actions → Type a command** accepts cues such as `wave`. Microphone input requires the opt-in [voice launcher](../native/launch/Voice.command) and [offline recognizer](../native/partners/voice/README.md).
