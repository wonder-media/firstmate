import os, pathlib as p, subprocess as s, json, http.server, threading, functools, shutil
R=p.Path.cwd(); E=p.Path('~/.no-mistakes/evidence/01M96VGEW4GTKRS1NBFYPGV8YV'); H=R/'.browser-test'; H.mkdir(exist_ok=True)
for d in ['user','tmp','www']: (H/d).mkdir(exist_ok=True)
(H/'www/index.html').write_text('''<!doctype html><html><head><title>Snapshot stylesheet probe</title><style>body{font:20px sans-serif;background:#eef3f8;color:#183047;padding:48px}.card{padding:32px;background:white;border:3px solid #168c60;border-radius:12px} .tag{color:#168c60}</style><style id="disabled">body{display:none}</style><style media="print">.card{display:none}</style></head><body><article class="card"><h1>Firstmate snapshot probe</h1><p class="tag">Readable CSS and cascade order preserved</p><p id="adopted">Adopted stylesheet stays active</p><button onclick="document.body.dataset.unsafe='yes'">Captured button</button></article><script>document.querySelector('#disabled').sheet.disabled=true; const sheet=new CSSStyleSheet();sheet.replaceSync('#adopted { font-weight:700;color:rgb(25,80,170) }');document.adoptedStyleSheets=[sheet];</script></body></html>''')
server=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(http.server.SimpleHTTPRequestHandler,directory=str(H/'www')))
thread=threading.Thread(target=server.serve_forever);thread.start()
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','CHROME_DEVTOOLS_AXI_'))}; env.update(HOME=str(H/'user'),TMPDIR=str(H/'tmp'),CHROME_DEVTOOLS_AXI_SESSION='fm-live-snapshot-1206',CHROME_DEVTOOLS_AXI_PORT='19384',CHROME_DEVTOOLS_AXI_USER_DATA_DIR=str(H/'profile'))
logs=[]
def run(a,timeout=90):
    z=s.run(a,env=env,stdout=s.PIPE,stderr=s.STDOUT,text=True,timeout=timeout)
    logs.append('$ '+' '.join(a[:3])+'\n'+z.stdout+f'\n[exit {z.returncode}]')
    (E/'browser.log').write_text('\n'.join(logs)); assert z.returncode==0,z.stdout;return z.stdout
try:
    url=f'http://127.0.0.1:{server.server_port}/index.html'
    
    try: run(['chrome-devtools-axi','open',url])
    except AssertionError:
        run(['chrome-devtools-axi','pages'])
        run(['chrome-devtools-axi','selectpage','2'])
    run(['chrome-devtools-axi','emulate','--viewport','1100x750x1'])
    run(['chrome-devtools-axi','screenshot',str(E/'snapshot-source.png')])
    source=(R/'bin/fm-lavish-url.sh').read_text(); expr=source.split('browser eval --full "',1)[1].split('" \\\n',1)[0]
    (H/'eval.txt').write_text(run(['chrome-devtools-axi','eval','--full',expr]))
    capture=run(['python3','bin/fm-lavish-url.py','decode-eval',str(H/'eval.txt')]); (H/'capture.json').write_text(capture)
    run(['python3','bin/fm-lavish-url.py','build','--capture',str(H/'capture.json'),'--url',url,'--viewport','desktop','--viewport-size','1100x750','--skill-dir',str(R/'.agents/skills/lavish-url'),'--out',str(H/'www/snapshot.html'),'--meta-out',str(E/'snapshot-meta.json'),'--captured-at','2026-12-06T23:00:00Z'])
    shutil.copyfile(H/'www/snapshot.html',E/'snapshot.html')
    run(['chrome-devtools-axi','open',url.replace('index.html','snapshot.html')])
    state=run(['chrome-devtools-axi','eval','--full',"() => ({visible:getComputedStyle(document.body).display, card:getComputedStyle(document.querySelector('.card')).borderColor, adopted:getComputedStyle(document.querySelector('#adopted')).color, disabled:document.querySelector('#disabled').textContent, handler:document.querySelector('button').getAttribute('onclick')})"])
    assert 'rgb(22, 140, 96)' in state and 'rgb(25, 80, 170)' in state and 'none' not in state and 'null' in state,state
    run(['chrome-devtools-axi','screenshot',str(E/'snapshot-rendered.png')])
finally:
    try: run(['chrome-devtools-axi','stop'],30)
    finally: server.shutdown();server.server_close();thread.join();(E/'browser.log').write_text('\n'.join(logs))
