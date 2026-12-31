"""Bound concurrent local Blender jobs and their CPU rendering threads."""
import fcntl
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

root=Path(__file__).resolve().parents[2]
os.umask(0o077)
exe=Path(os.environ.get('BLENDER',shutil.which('blender') or root/'local-inputs/toolchain/Blender.app/Contents/MacOS/Blender'))
if not exe.is_file():
    raise SystemExit("Set BLENDER to the Blender 4.5.8 binary")
cache=root/'private/dec31/jobs'
cache.mkdir(parents=True,exist_ok=True)
queue=(cache/'admission').open('a')
fcntl.flock(queue,fcntl.LOCK_EX)
locks=[(cache/str(i)).open('a') for i in range(2)]
while True:
    for lock in locks:
        try:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:
            continue
        fcntl.flock(queue,fcntl.LOCK_UN)
        args=[str(exe),'--background','--factory-startup','--offline-mode','--threads','3',
              '--python-exit-code','1','--python',str(Path(sys.argv[1]).resolve()),'--',*sys.argv[2:]]
        sys.exit(subprocess.call(args,env={**os.environ,'OMP_NUM_THREADS':'3','OPENBLAS_NUM_THREADS':'1'}))
    time.sleep(.5)
