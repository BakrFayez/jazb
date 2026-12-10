from pathlib import Path
import zipfile
root=Path('.');roots=['src','electron','public','scripts','build','design-inputs'];files=[]
for name in roots:files.extend(p for p in Path(name).rglob('*') if p.is_file())
files.extend(Path(name) for name in ['package.json','package-lock.json','README-AR.md','DESIGN.md','tsconfig.json','tsconfig.electron.json','vite.config.ts','index.html','UPDATE-AR.md','update.config.json','dev-app-update.yml'])
files.extend(p for p in Path('evidence').iterdir() if p.is_file() and p.suffix in ['.json','.md','.png','.txt'] and not p.name.startswith('history-export'))
files.extend(p for p in Path('evidence/updates').glob('*') if p.is_file() and p.suffix in ['.png','.json'])
files.extend(p for p in Path('release').glob('*') if p.suffix in ['.yml','.blockmap'])
with zipfile.ZipFile('release/jazb-source.zip','w',zipfile.ZIP_DEFLATED,compresslevel=6) as archive:
 for p in sorted(set(files)):archive.write(p,Path('jazb')/p)
print(Path('release/jazb-source.zip').stat().st_size)
