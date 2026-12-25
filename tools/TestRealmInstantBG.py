# The private test realm's bots wait 60 s for real players before they fill a
# battleground (BotTeams.cpp, WarTick: "since[f.map] += 5000) <= 60000"). This
# sets that number in the RUNNING test server's memory: no restart, no file
# changed, gone when the server restarts. Only ever the test realm (dctest).
#   wsl -d Ubuntu-24.04 -u root -- python3 /mnt/c/Games/OctoWoW/Interface/AddOns/OctoBG/tools/TestRealmInstantBG.py [seconds]
# seconds: 0 = at once (default), 60 = as built.
import os, re, struct, subprocess, sys

EXE = '/home/bdot1/dctest/run/bin/mangosd'
CONF = '/home/bdot1/dctest/run/etc/mangosd.conf'
# lea edx,[rbx+5000]; mov [rax+24h],edx; cmp edx,imm32
CODE = re.compile(re.escape(bytes.fromhex('8d938813000089502481fa')) + b'(.{4})\x0f\x86', re.S)

seconds = int(sys.argv[1]) if len(sys.argv) > 1 else 0
if not 0 <= seconds <= 600:
    sys.exit('seconds: 0 to 600')

pids = subprocess.run(['pgrep', '-f', '^./mangosd -c ' + re.escape(CONF)], capture_output=True, text=True).stdout.split()
if len(pids) != 1:
    sys.exit('the test realm is not running (or runs twice): nothing changed')
pid = pids[0]
if os.readlink(f'/proc/{pid}/exe').replace(' (deleted)', '') != EXE:
    sys.exit('that is not the test realm: nothing changed')

with open(f'/proc/{pid}/maps') as f:
    code = [l.split() for l in f if EXE in l and ' r-xp ' in l]
if len(code) != 1:
    sys.exit('unexpected program layout: nothing changed')
start, end = (int(v, 16) for v in code[0][0].split('-'))

with open(f'/proc/{pid}/mem', 'r+b', buffering=0) as mem:
    mem.seek(start)
    text = b''
    while len(text) < end - start:
        part = mem.read(end - start - len(text))
        if not part:
            sys.exit('could not read the program: nothing changed')
        text += part
    hits = list(CODE.finditer(text))
    if len(hits) != 1:
        sys.exit(f'the wait was found {len(hits)} times instead of once: nothing changed')
    at = start + hits[0].start(1)
    was = struct.unpack('<I', hits[0].group(1))[0]
    if was > 600000:
        sys.exit(f'unexpected value {was}: nothing changed')
    mem.seek(at)
    mem.write(struct.pack('<I', seconds * 1000))
    mem.seek(at)
    now = struct.unpack('<I', mem.read(4))[0]
print(f'test realm (pid {pid}): bots wait {was // 1000} s -> {now // 1000} s')
