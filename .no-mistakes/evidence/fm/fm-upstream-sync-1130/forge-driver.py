import os, pathlib, socketserver, ssl, threading, subprocess, json, datetime
root=pathlib.Path.cwd(); lab=root/'.test-phase/forge'; home=lab/'home'
for x in ['config','state','gh']: (home/x).mkdir(parents=True,exist_ok=True)
(home/'config/pr-follow').touch()
(home/'config/github-app-credentials').write_text(str(lab/'unused-credentials.json')+'\n')
app='synthetic-app-installation-token-1234567890'; ambient='synthetic-personal-token-0987654321'
cache=home/'state/github-app-installation-token.json'
cache.write_text(json.dumps({'token':app,'expires_at':(datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(hours=1)).isoformat()})); cache.chmod(0o600)
seen=[]
ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(lab/'cert.pem',lab/'key.pem')
class Handler(socketserver.BaseRequestHandler):
 def handle(self):
  s=self.request; s.settimeout(10)
  def header(sock):
   b=b''
   while b'\r\n\r\n' not in b: b+=sock.recv(1)
   return b.decode()
  h=header(s)
  with s as tls:
   attrs={l.split(':',1)[0].lower():l.split(':',1)[1].strip() for l in h.split('\r\n')[1:] if ':' in l}
   body=b''; length=int(attrs.get('content-length','0'))
   while len(body)<length: body+=tls.recv(length-len(body))
   identity='app' if attrs.get('authorization')==f'token {app}' else 'ambient' if attrs.get('authorization')==f'token {ambient}' else 'unknown'
   seen.append({'request':h.split('\r\n')[0],'identity':identity})
   data={'data':{'repository':{'pullRequest':{'state':'MERGED','headRefOid':'a'*40,'reviewDecision':'APPROVED','statusCheckRollup':{'contexts':{'nodes':[]}}}}}}
   out=json.dumps(data).encode(); tls.sendall(b'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: '+str(len(out)).encode()+b'\r\nConnection: close\r\n\r\n'+out)
class Server(socketserver.ThreadingUnixStreamServer): allow_reuse_address=True; daemon_threads=True
sock=root/'.forge.sock'
(home/'gh/config.yml').write_text('http_unix_socket: '+str(sock)+'\n')
server=Server(str(sock),Handler); thread=threading.Thread(target=server.serve_forever); thread.start()
try:
 env={'PATH':os.environ['PATH'],'HOME':str(home),'FM_HOME':str(home),'GH_CONFIG_DIR':str(home/'gh'),'GH_TOKEN':ambient,'GITHUB_TOKEN':ambient,'GH_TELEMETRY':'false','GH_NO_UPDATE_NOTIFIER':'1','TMPDIR':str(root/'.test-phase/tmp')}
 cmd=['bash',os.environ.get('POLL_SCRIPT','bin/fm-pr-poll.sh'),'--snapshot','github','https://github.com/example/project/pull/1','github.com','example/project','1']
 for expected in ['app','ambient']:
  if expected=='ambient': (home/'config/github-app-credentials').unlink()
  p=subprocess.run(cmd,env=env,capture_output=True,text=True,timeout=20)
  print('expected_identity=',expected,'exit=',p.returncode,'output=',p.stdout.strip(),'stderr=',p.stderr.strip(),flush=True)
  print('requests=',seen,flush=True)
  assert p.returncode==0 and json.loads(p.stdout)['state']=='MERGED'
  assert seen[-1]['identity']==expected
 print('Real gh snapshot used cached App identity when opted in, and ambient identity only without the preference. Local Unix-socket forge emulator; synthetic tokens; no GitHub contacted.')
finally:
 server.shutdown();server.server_close();thread.join();sock.unlink(missing_ok=True)
