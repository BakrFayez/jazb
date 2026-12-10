"""Public real media fixture; requires ffmpeg and internet. No simulated downloads."""
from pathlib import Path
import urllib.request,subprocess
folder=Path('evidence/fixtures');folder.mkdir(parents=True,exist_ok=True)
clip=folder/'clip.mp4'
if not clip.exists():urllib.request.urlretrieve('https://media.w3.org/2010/05/bunny/trailer.mp4',clip)
subprocess.run(['ffmpeg','-y','-v','error','-i',str(clip),'-c','copy','-f','hls','-hls_time','4','-hls_playlist_type','vod','-hls_segment_filename',str(folder/'segment%03d.ts'),str(folder/'stream.m3u8')],check=True)
