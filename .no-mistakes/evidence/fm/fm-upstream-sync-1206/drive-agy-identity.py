import os,pathlib as p,subprocess as s,time
R=p.Path.cwd();E=p.Path('~/.no-mistakes/evidence/01M96VGEW4GTKRS1NBFYPGV8YV');L=R/'.a';logs=[]
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','NO_MISTAKES','HERDR','REX_')) and k not in ('TMUX','TMUX_PANE')};env.update(FM_HOME=str(L),HOME=str(L/'user'),TMUX_TMPDIR=str(L/'tmux'),TMPDIR=str(R/'test-phase-tmp'))
def run(a,expected=0):
 z=s.run(list(map(str,a)),env=env,stdout=s.PIPE,stderr=s.STDOUT,text=True,timeout=20);logs.append('$ '+' '.join(map(str,a))+'\n'+z.stdout+f'\n[exit {z.returncode}]');(E/'agy-identity.log').write_text('\n'.join(logs))
 if expected is not None:assert z.returncode==expected,logs[-1]
 return z.stdout
T=['tmux','-L','fm-lab']
try:
 run(['bash','bin/fm-lab-home.sh','create',L]);(L/'tmux').mkdir();(L/'user').mkdir();(L/'config/agy-async').touch()
 run(T+['new-session','-d','-s','primary','-x','120','-y','40','-c',str(R),'-e','FM_HOME='+str(L),'agy']);time.sleep(3)
 pid=run(T+['display-message','-p','-t','primary','#{pane_pid}']).strip();run(['ps','-p',pid,'-o','pid=,comm='])
 ident=run(['bash','-c','. bin/fm-wake-lib.sh; . bin/fm-session-lock-lib.sh; fm_session_pid_identity "$1"','_',pid]).strip()
 (L/'state/.agy-rewake-channel').write_text('lock_pid='+pid+'\ndelegate_secret=synthetic-disposable-secret\n');(L/'state/.agy-rewake-channel').chmod(0o600)
 env.update(FM_AGY_SESSION_OWNER_PID=pid,FM_AGY_SESSION_OWNER_IDENTITY=ident)
 script='. bin/fm-wake-lib.sh; . bin/fm-session-lock-lib.sh; fm_session_lock_agy_delegate_adopt; if fm_session_lock_agy_delegate "$FM_HOME/state" "$FM_AGY_SESSION_OWNER_PID"; then echo accepted; else echo rejected; exit 1; fi'
 # fd 8 carries the disposable proof; production code validates real PID/name/identity.
 run(['bash','-c','exec 8<<<synthetic-disposable-secret; '+script])
 run(['bash','-c','exec 8<<<wrong-secret; '+script],1)
 env['FM_AGY_SESSION_OWNER_IDENTITY']='wrong-generation'
 run(['bash','-c','exec 8<<<synthetic-disposable-secret; '+script],1)
finally:
 run(T+['kill-server'],expected=None);(E/'agy-identity.log').write_text('\n'.join(logs))
