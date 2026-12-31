from pathlib import Path
import subprocess
import wave

out = Path(__file__).resolve().parent
phrases = {
    "01-start-meeting": "start meeting",
    "02-show-deck": "show deck",
    "03-show-mail": "show mail",
    "04-close-a": "close feed A",
    "05-close-b": "close feed B",
    "06-switch-board": "switch board",
    "07-hand-over": "pass the deck",
    "08-wave": "wave",
    "09-bow": "bow",
    "10-apply-18": "apply amber",
    "11-discard-19": "discard draft",
    "12-restore-17": "restore blue",
    "13-next": "next cue",
    "14-pause": "pause",
    "15-resume": "resume",
    "16-stop": "stop rehearsal",
    "17-show-page": "show paper",
    "18-write": "write a note",
    "19-show-screen": "show screen",
    "20-beads": "count beads",
    "21-unknown": "open the banana",
    "22-ambiguous": "show deck and show mail",
    "23-fragment": "show",
}
for name, phrase in phrases.items():
    aiff = out / f"{name}.aiff"
    wav = out / f"{name}.wav"
    subprocess.run(["/usr/bin/say", "-v", "Samantha", "-r", "185", "-o", str(aiff), phrase], check=True)
    subprocess.run(["/usr/bin/afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", str(aiff), str(wav)], check=True)
    aiff.unlink()

silence = out / "24-silence.wav"
with wave.open(str(silence), "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(16000)
    f.writeframes(b"\0\0" * 16000)
print(f"generated {len(phrases)} locally synthesized cases and one silent WAV")
