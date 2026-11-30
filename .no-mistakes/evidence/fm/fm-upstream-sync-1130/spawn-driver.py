import pathlib,subprocess,os,json,datetime,time
r=pathlib.Path.cwd(); lab=r/'.s'; evidence=pathlib.Path('~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ')
subprocess.run(['bash','bin/fm-lab-home.sh','create',str(lab)],check=True)
for d in ['tmux','account-a','account-b','project']:(lab/d).mkdir()
env={'PATH':os.environ['PATH'],'HOME':str(lab),'FM_HOME':str(lab),'TMUX_TMPDIR':str(lab/'tmux'),'TMPDIR':str(r/'.test-phase/tmp'),'TREEHOUSE_ROOT':str(lab/'pool'),'SHELL':'/bin/bash','TERM':'xterm-256color','GIT_CONFIG_GLOBAL':'/dev/null','GIT_CONFIG_NOSYSTEM':'1','OPENAI_BASE_URL':'http://127.0.0.1:9/v1','CODEX_HOME':str(lab/'account-a')}
def run(args,**kw):return subprocess.run(args,env=env,capture_output=True,text=True,**kw)
for a in ['account-a','account-b']:
 p=subprocess.run(['codex','login','--with-api-key'],env={**env,'CODEX_HOME':str(lab/a)},input='sk-fm-local-synthetic\n',capture_output=True,text=True,timeout=15);assert p.returncode==0
(lab/'config/codex-accounts').write_text(str(lab/'account-a')+'\n'+str(lab/'account-b')+'\n')
(lab/'config/crew-harness').write_text('codex\n');(lab/'config/crew-autocompact').write_text('50%\n')
(lab/'account-b/models_cache.json').write_text(json.dumps({'fetched_at':datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),'models':[{'slug':'gpt-6.2-sol','visibility':'list','context_window':200000,'effective_context_window_percent':80}]}))
(lab/'data/cache-proof').mkdir(); (lab/'data/cache-proof/brief.md').write_text('# Task\n## Captain\'s intent\nLocal account-selection verification; do not change any files or contact external services.\n\n## Firstmate spec\nRemain idle.\n')
for c in [['git','init','-b','main',str(lab/'project')],['git','-C',str(lab/'project'),'-c','user.name=Fixture','-c','user.email=fixture@example.invalid','commit','--allow-empty','-m','initial']]:
 p=run(c);assert p.returncode==0,p.stderr
# A real Codex process supplies the idle lab terminal. It uses only a disposable
# synthetic account; model requests, if attempted by the worker, stay on loopback.
tm=['tmux','-L','fm-lab']
try:
 p=run(tm+['new-session','-d','-s','firstmate','-n','primary','-x','120','-y','35','-c',str(r),'-e','FM_HOME='+str(lab),'codex']);assert p.returncode==0,p.stderr
 env['TMUX']=run(tm+['display-message','-p','-t','firstmate:primary','#{socket_path},#{pid},0']).stdout.strip()
 p=run(['bash','bin/fm-spawn.sh','cache-proof',str(lab/'project'),'--mode','local-only','--yolo','off','--harness','codex','--backend','tmux','--account',str(lab/'account-b'),'--model','gpt-6.1-sol'],timeout=90)
 print('spawn_exit=',p.returncode, '\n',p.stdout,p.stderr,flush=True)
 meta=lab/'state/cache-proof.meta'
 if meta.exists():print(meta.read_text(),flush=True)
 time.sleep(3)
 windows=run(tm+['list-windows','-t','firstmate','-F','#{window_name} #{pane_pid}']).stdout
 print('windows:',windows,flush=True)
 pairs=[tuple(map(int,line.split())) for line in subprocess.check_output(['ps','-ax','-o','pid=,ppid='],text=True).splitlines()]
 owned={int(line.split()[1]) for line in windows.splitlines() if line.startswith('fm-cache-proof ')}
 for _ in range(8): owned.update(pid for pid,parent in pairs if parent in owned)
 args=subprocess.check_output(['ps','-p',','.join(map(str,owned)),'-o','args='],text=True)
 print('Worker process arguments:',args,flush=True)
 assert 'model_auto_compact_token_limit=80000' in args, 'selected cache compaction missing from real worker argv'
 for w in windows.splitlines():
  name,pid=w.split(); print('screen',name,run(tm+['capture-pane','-p','-t','firstmate:'+name]).stdout,flush=True)
 assert p.returncode==0,'spawn did not reach a real worker'
 assert 'model=gpt-6.2-sol' in meta.read_text()
 print('Selected-account model cache was used by real spawn with real tmux and Treehouse.')
finally:
 p=run(tm+['kill-server']);print('private tmux cleanup=',p.returncode,flush=True)
