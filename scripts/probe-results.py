import json,subprocess
from pathlib import Path
report=json.loads(Path('evidence/integration-report.json').read_text());out=[]
for test in report['tests']:
 for job in test.get('jobs',[test]):
  if job.get('path') and Path(job['path']).exists():
   p=Path(job['path']);v=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_format','-show_streams','-of','json',str(p)]));out.append({'test':test['type'],'path':str(p),'bytes':p.stat().st_size,'duration':v['format'].get('duration'),'streams':[{k:s.get(k) for k in ['codec_type','codec_name','width','height']} for s in v['streams']]})
Path('evidence/media-probes.json').write_text(json.dumps(out,ensure_ascii=False,indent=2))
