"""Run a foreground test. Admit one waiter at a time and at most two browsers."""
import fcntl
import os
from pathlib import Path
import subprocess
import sys
import time
from contextlib import ExitStack

def run(args):
    os.umask(0o077)
    base=Path(__file__).resolve().parent.parent/"private/slots"
    base.mkdir(exist_ok=True,parents=True)
    exclusive=args[0]=="--exclusive"
    cmd=args[1:] if exclusive else args
    with ExitStack() as stack:
        queue=stack.enter_context((base/"admission").open("a"))
        print("Waiting for local browser slot",flush=True)
        fcntl.flock(queue,fcntl.LOCK_EX)
        gate=stack.enter_context((base/"gate").open("a"))
        fcntl.flock(gate,fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH)
        slots=[stack.enter_context((base/str(n)).open("a")) for n in (0,1)]
        while True:
            for i,f in enumerate(slots):
                try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
                except BlockingIOError:continue
                fcntl.flock(queue,fcntl.LOCK_UN)
                print(f"Browser slot {i+1} in use"+(" (exclusive)" if exclusive else ""),flush=True)
                return subprocess.call(cmd,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"})
            time.sleep(.25)

if __name__=="__main__":
    sys.exit(run(sys.argv[1:]))
