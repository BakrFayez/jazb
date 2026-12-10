from pathlib import Path
import json,struct,hashlib,subprocess,zipfile
out=[]
for p in [Path('release/win-unpacked/Jazb.exe'),Path('release/Jazb-1.0.0-x64.exe')]:
 b=p.read_bytes();offset=struct.unpack_from('<I',b,0x3c)[0]
 assert b[:2]==b'MZ' and b[offset:offset+4]==b'PE\0\0' and len(b)>100000
 out.append({'file':str(p),'bytes':len(b),'machine':hex(struct.unpack_from('<H',b,offset+4)[0]),'sha256':hashlib.sha256(b).hexdigest()})
with zipfile.ZipFile('release/Jazb-1.0.0-x64-portable.zip') as z:
 assert z.testzip() is None
 assert 'Jazb/Jazb.exe' in z.namelist()
 out.append({'file':'release/Jazb-1.0.0-x64-portable.zip','zipIntegrity':'passed','entries':len(z.namelist())})
Path('evidence/release-check.json').write_text(json.dumps(out,indent=2));print(json.dumps(out,indent=2))
