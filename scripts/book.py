from pathlib import Path
import base64,re
def asset(name):return Path('brand/'+name+'.svg').read_text().replace('height="88"','')
def img(url):return 'data:image/png;base64,'+base64.b64encode(Path(url).read_bytes()).decode()
s='''<!doctype html><html lang="en"><meta charset="utf-8"><title>Duetto — Product and engineering proposal</title><style>
@page{size:800px 1040px;margin:0}*{box-sizing:border-box}body{margin:0;font:17px/1.43 Arial,sans-serif;color:#191a17;--l:#c1fa53;--g:#f6f4ea;--i:#151613}
article{width:800px;height:1040px;padding:48px 56px;position:relative;background:var(--g);break-after:page;overflow:hidden}article:last-child{break-after:auto}
header,footer,.row{display:flex;align-items:center;justify-content:space-between}header,footer,.eyebrow,th,.cap{font:13px 'Liberation Mono',monospace;text-transform:uppercase;letter-spacing:1px}header{border-bottom:1px solid #96978c;padding-bottom:19px;margin-bottom:35px}footer{position:absolute;bottom:32px;left:56px;right:56px;border-top:1px solid #96978c;padding-top:15px;font-size:12px}header svg{width:110px}
h1,h2,h3,p{margin:0}h1{font-size:51px;line-height:1;letter-spacing:-2.3px;max-width:680px;text-wrap:balance;margin:0 0 17px}p{color:#373931;line-height:1.45}h3{margin:26px 0 5px;letter-spacing:-.55px;font-size:21px;line-height:1.15}h1+p{font-size:21px;letter-spacing:-.35px;line-height:1.34;color:#34362f;margin-bottom:26px}aside{background:#dff8ab;padding:18px 22px;font-size:16px;margin-top:27px;border-left:4px solid #24261e}aside b{display:block;font-size:18px;margin-bottom:3px}table{width:100%;border-collapse:collapse;font-size:15.5px;line-height:1.33}th{background:#22231f;color:var(--l);text-align:left;padding:13px 10px;font-size:12px}td{padding:12px 10px;vertical-align:top;border-bottom:1px solid #b2b4a9}td:first-child{width:22%;font-weight:bold}td:nth-child(2){width:37%}a{color:#385b09;text-underline-offset:3px}p:has(a){margin:6px 0;font-size:16px}
.cover{background:#151613;color:#f6f1df}.cover header,.cover footer{border-color:#51524a}.cover header svg{width:184px}.cover h1{font-size:87px;letter-spacing:-5px;margin-top:65px}.cover h1 span{color:var(--l)}.cover .art{position:absolute;top:377px;left:0;width:800px}.cover .art svg{width:100%}.cover .row{position:absolute;bottom:113px;left:56px;right:56px;font-size:20px;line-height:1.3}.cover small{font-size:15px;color:#b9bbaf}.cover footer{color:var(--l)}
.shot{background:#191a17;color:var(--g)}.shot p{color:#c7c8be}.shot header,.shot footer{border-color:#54564e}.shot header span,.shot h3{color:var(--l)}img{width:100%;display:block;border-radius:10px}.pair{display:grid;grid-template-columns:1fr 1fr;gap:26px;font-size:16px}.pair h3{margin-top:22px}.shot h1{font-size:46px}.shot h1+p{font-size:19px;margin-bottom:20px}
.net{background:var(--i);padding:22px;color:var(--g);display:grid;grid-template-columns:1fr 145px 1fr;align-items:center;text-align:center;font-size:14px}.mac{border:1px solid #56574d;padding:12px}.mac b{color:var(--l)}.mac div{background:#32342c;padding:8px;margin-top:9px}.net .cap{color:var(--l);font-size:12px}.net .sig{grid-column:span 3;margin-top:15px;color:#c7c8be}.net i{display:block;font:12px monospace;color:#c7c8be;margin-top:8px}.code{background:var(--i);padding:16px 21px;color:#f6f1df;font:15px/1.65 'Liberation Mono',monospace}.code b{color:var(--l)}.dense p{font-size:16.5px}.dense h3{margin-top:20px}.dense h1+p{font-size:20px}.dense h1{font-size:47px}
article:not(.shot,.cover){font-size:16px}article:not(.shot,.cover) p{line-height:1.38}article:not(.shot,.cover) h3{margin-top:19px;font-size:20px}article:not(.shot,.cover) h1{font-size:46px}article:not(.shot,.cover) h1+p{font-size:19px;margin-bottom:21px}article:not(.shot,.cover) header{margin-bottom:28px}aside{margin-top:20px;font-size:15.5px;padding:15px 19px}td{padding:10px 9px}table{font-size:15px} .dense p{font-size:16px}.matrix table{font-size:14.5px}.matrix td{padding:6px 7px}.matrix td:first-child{width:15%}.matrix td:nth-child(2){width:34%}.matrix th{font-size:11px}article:nth-child(n+15) p:has(a){margin:5px 0;font-size:15px}article:nth-child(n+15) h3{margin-top:16px}article:nth-child(16) p{font-size:15px}article:nth-child(16) h3{margin-top:11px}</style><body>'''
def footer(n):return f'<footer><span>Duetto &nbsp; / &nbsp; Proposal 0.3</span><span>Live 12 &nbsp; + &nbsp; macOS</span><span>{n:02} &nbsp; / &nbsp; 22</span></footer></article>'
s+='<article class="cover"><header>'+asset('duetto-logo')+'<span>Product & engineering proposal</span></header><h1>One Live Set.<br><span>Two studios.</span></h1><div class="art">'+asset('duetto-mark')+'</div><div class="row"><div>Multiplayer editing for Ableton Live 12<br><small>Independent concept &nbsp; / &nbsp; macOS first</small></div><div style="text-align:right">Marco & Andrea<br><small>28 December 2026</small></div></div>'+footer(1)
def mac(title):return '<div class="mac"><b>'+title+'</b><div>Live 12 + Python bridge</div><i>↕ &nbsp; TCP / loopback</i><div>Duetto · Rust service</div></div>'
source=Path('Project.md').read_text()
blocks=iter(['[network]', '[protocol]'])
source=re.sub(r'```text.*?```',lambda _:next(blocks),source,flags=re.S)
for n,a in enumerate(source.split('\n## ')[1:],2):
 lines=a.strip().splitlines();shot=n in [3,4,5,6];cl='matrix' if 17<=n<=20 else 'shot' if shot else 'dense' if n in [8,9,14] else ''
 s+=f'<article class="{cl}"><header>'+asset('duetto-logo' if shot else 'ink-logo')+'<span>'+lines[0]+'</span></header>'
 table=False;pair=False
 for line in lines[1:]:
  if not line or line.startswith('| ---'): continue
  if table and not line.startswith('|'):s+='</table>';table=False
  if line.startswith('# '):s+='<h1>'+line[2:]+'</h1>'
  elif line.startswith('### '):
   if shot:s+='</div><div>' if pair else '<div class="pair"><div>';pair=True
   s+='<h3>'+line[4:]+'</h3>'
  elif line.startswith('!'):s+='<img src="'+img(line.split('(')[1][:-1])+'">'
  elif line.startswith('|'):
   tag='td' if table else 'th'
   if not table:s+='<table>';table=True
   s+='<tr>'+''.join(f'<{tag}>'+q.strip()+f'</{tag}>' for q in line.split('|')[1:-1])+'</tr>'
  elif line.startswith('>'):s+='<aside><b>'+line[2:].replace(' | ','</b>')+'</aside>'
  elif line=='[network]':s+='<div class="net">'+mac('Marco &nbsp; / &nbsp; Host')+'<div class="cap">WebRTC<br>⟵ &nbsp; ⟶<br>Data + files</div>'+mac('Andrea &nbsp; / &nbsp; Guest')+'<div class="sig">Connection setup &nbsp; · &nbsp; WSS signalling or manual exchange</div></div>'
  elif line=='[protocol]':s+='<div class="code"><b>PROPOSE</b> &nbsp; epoch 7 &nbsp;·&nbsp; Andrea #84 &nbsp;·&nbsp; filter_9.freq &nbsp;·&nbsp; 2190 Hz<br><b>COMMIT &nbsp;</b> &nbsp; seq 1824 &nbsp;·&nbsp; final &nbsp;·&nbsp; generation 3<br><b>ACK &nbsp; &nbsp;</b> &nbsp; seq 1824 &nbsp;·&nbsp; Marco &nbsp;·&nbsp; applied 2190 Hz</div>'
  else:s+='<p>'+re.sub(r'\[(.*?)\]\((.*?)\)',r'<a href="\2">\1</a>',line)+'</p>'
 if table:s+='</table>'
 if pair:s+='</div></div>'
 s+=footer(n)
Path('book.html').write_text(s+'</body></html>')
