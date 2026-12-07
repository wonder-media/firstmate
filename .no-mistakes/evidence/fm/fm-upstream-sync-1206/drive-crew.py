import os,pathlib as p,subprocess as s,time,shutil
R=p.Path.cwd();E=p.Path('~/.no-mistakes/evidence/01M96VGEW4GTKRS1NBFYPGV8YV');L=R/'.c';logs=[]
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','NO_MISTAKES','TASKS_AXI','HERDR','REX_')) and k not in ('TMUX','TMUX_PANE','CODEX_HOME','CLAUDE_CONFIG_DIR')}
env.update(FM_HOME=str(L),TMUX_TMPDIR=str(L/'tmux'),HOME=str(L/'user'),CODEX_HOME=str(L/'codex'),TMPDIR=str(R/'test-phase-tmp'),FM_BACKEND='tmux',FM_CREW_STATE_NO_FORGE='1',NM_HOME=str(L/'nm'),GIT_CONFIG_GLOBAL='/dev/null',GIT_CONFIG_NOSYSTEM='1')
def run(args,expected=0,timeout=30):
 z=s.run(list(map(str,args)),env=env,stdout=s.PIPE,stderr=s.STDOUT,text=True,timeout=timeout);logs.append('$ '+' '.join(map(str,args))+'\n'+z.stdout+f'\n[exit {z.returncode}]');(E/'crew-live.log').write_text('\n'.join(logs))
 if expected is not None: assert z.returncode==expected,logs[-1]
 return z.stdout
T=['tmux','-L','fm-lab']
try:
 run(['bash','bin/fm-lab-home.sh','create',L]);(L/'tmux').mkdir();(L/'user').mkdir();(L/'codex').mkdir()
 run(T+['new-session','-d','-s','primary','-n','fm-code','-x','120','-y','40','-c',str(R),'-e','FM_HOME='+str(L),'codex'])
 time.sleep(4);run(T+['capture-pane','-p','-t','primary:fm-code','-S','-80'])
 socket=run(T+['display-message','-p','-t','primary:fm-code','#{socket_path}']).strip();env['TMUX']=socket+',0,0'
 wt=L/'project';run(['git','init','-q','-b','fm/code',wt]);run(['git','-C',wt,'-c','user.name=Fixture','-c','user.email=fixture@example.invalid','commit','--allow-empty','-qm','Synthetic local task'])
 sha=run(['git','-C',wt,'rev-parse','HEAD']).strip()
 meta=L/'state/code.meta';meta.write_text(f'window=primary:fm-code\nbackend=tmux\nworktree={wt}\nproject={wt}\nkind=ship\nmode=local-only\nharness=codex\n')
 status=L/'state/code.status';status.write_text('done: ready in branch fm/code\n')
 out=run(['bash','bin/fm-crew-state.sh','code'],timeout=60);assert 'state: unknown' in out,out
 (L/'config/done-head-latch').touch()
 out=run(['bash','bin/fm-crew-state.sh','code'],timeout=60);assert 'state: done' in out,out;assert 'local_done_head='+sha in meta.read_text()
 shutil.copyfile(meta,E/'codex-done-record.txt')
 # Once the worker says it resumed, stale completion is not current truth.
 status.write_text('done: ready in branch fm/code\nworking: follow-up edits\n')
 out=run(['bash','bin/fm-crew-state.sh','code'],timeout=60);assert 'state: done' not in out,out
 # A coordinator's declared blocker must survive an unavailable lifecycle.
 run(T+['new-window','-d','-n','fm-mate','-c',str(R),'/bin/sh'])
 sm=L/'mate';sm.mkdir();(L/'state/mate.meta').write_text(f'window=primary:fm-mate\nbackend=tmux\nworktree={sm}\nproject={sm}\nkind=secondmate\nharness=claude\nhome={sm}\n')
 (L/'state/mate.status').write_text('blocked: synthetic vendor access unavailable\n')
 out=run(['bash','bin/fm-crew-state.sh','mate'],timeout=60);assert 'state: blocked' in out and 'vendor access' in out,out
finally:
 run(T+['kill-server'],expected=None);(E/'crew-live.log').write_text('\n'.join(logs))
