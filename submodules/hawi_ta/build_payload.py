import argparse
import struct
import subprocess
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--clang', default='clang')
parser.add_argument('--linker', default='ld.lld')
parser.add_argument('--output', type=Path, default=Path('build'))
args = parser.parse_args()
root = Path(__file__).resolve().parent
out = args.output.resolve()
out.mkdir(parents=True, exist_ok=True)
for name in ('entry.S', 'payload.c'):
    command = [args.clang, '--target=aarch64-none-elf', '-Oz', '-ffreestanding', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-mcmodel=tiny', '-fvisibility=hidden', '-c', str(root / name), '-o', str(out / (name + '.o'))]
    subprocess.run(command, check=True)
subprocess.run([args.linker, '-T', str(root / 'payload.ld'), '-o', str(out / 'payload.elf'), str(out / 'entry.S.o'), str(out / 'payload.c.o')], check=True)
elf = (out / 'payload.elf').read_bytes()
shoff = struct.unpack_from('<Q', elf, 40)[0]
shsize, shnum, names_index = struct.unpack_from('<HHH', elf, 58)
headers = [struct.unpack_from('<IIQQQQIIQQ', elf, shoff + i * shsize) for i in range(shnum)]
names = elf[headers[names_index][4]:headers[names_index][4] + headers[names_index][5]]
payload_header = next(h for h in headers if names[h[0]:].split(b'\0')[0] == b'.payload')
payload = elf[payload_header[4]:payload_header[4] + payload_header[5]]
symbols = {}
for h in headers:
    if h[1] != 2:
        continue
    strings = headers[h[6]]
    strings = elf[strings[4]:strings[4] + strings[5]]
    for offset in range(h[4], h[4] + h[5], h[9]):
        name, _, _, _, value, _ = struct.unpack_from('<IBBHQQ', elf, offset)
        symbols[strings[name:].split(b'\0')[0].decode()] = value
assert symbols['hawi_entry'] == 0
header = '#ifndef HAWI_TA_PAYLOAD_H\n#define HAWI_TA_PAYLOAD_H\n'
header += 'static const unsigned char hawi_payload[] = {' + ','.join('0x%02x' % b for b in payload) + '};\n'
header += '#define HAWI_PAC_OFFSET %du\n#define HAWI_FALLBACK_OFFSET %du\n#endif\n' % (symbols['hawi_original_pac'], symbols['hawi_fallback_branch'])
(out / 'payload.h').write_text(header)
(out / 'payload.bin').write_bytes(payload)
print('payload bytes:', len(payload))
