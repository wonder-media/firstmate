import os,pathlib as p,subprocess as s,time,shutil,json
R=p.Path.cwd();E=p.Path('~/.no-mistakes/evidence/01M96VGEW4GTKRS1NBFYPGV8YV');L=R/'.l'
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','NO_MISTAKES','TASKS_AXI','HERDR','REX_')) and k not in ('TMUX','TMUX_PANE','CODEX_HOME','CLAUDE_CONFIG_DIR')}
env.update(FM_HOME=str(L),TMUX_TMPDIR=str(L/'tmux'),HOME=str(L/'user'),TMPDIR=str(R/'test-phase-tmp'),FM_BACKEND='tmux',FM_CREW_STATE_NO_FORGE='1',NM_HOME=str(L/'nm'),GIT_CONFIG_GLOBAL='/dev/null',GIT_CONFIG_NOSYSTEM='1')
logs=[]
def run(args,expected=0,timeout=30):
    z=s.run(list(map(str,args)),env=env,stdout=s.PIPE,stderr=s.STDOUT,text=True,timeout=timeout)
    logs.append('$ '+' '.join(map(str,args))+'\n'+z.stdout+f'\n[exit {z.returncode}]');(E/'runtime.log').write_text('\n'.join(logs))
    if expected is not None: assert z.returncode==expected,logs[-1]
    return z.stdout
T=['tmux','-L','fm-lab']
try:
    run(['bash','bin/fm-lab-home.sh','create',L]);(L/'tmux').mkdir();(L/'user').mkdir()
    # Start the real installed harness as primary on a private sized terminal.
    run(T+['new-session','-d','-s','primary','-x','120','-y','40','-c',str(R),'-e','FM_HOME='+str(L),'agy'])
    time.sleep(6)
    pane=run(T+['capture-pane','-p','-t','primary','-S','-100']);(E/'agy-primary.txt').write_text(pane)
    # Other endpoints are real idle shell panes with synthetic task records.
    run(T+['new-window','-d','-n','fm-mate','-c',str(R),'/bin/sh'])
    pane_id=run(T+['display-message','-p','-t','primary:fm-mate','#{pane_id}']).strip()
    socket=run(T+['display-message','-p','-t','primary:fm-mate','#{socket_path}']).strip();env['TMUX']=socket+',0,0'
    sm=L/'mate-home';(sm/'state').mkdir(parents=True)
    meta=L/'state/mate.meta';meta.write_text(f'window=primary:fm-mate\nbackend=tmux\nworktree={sm}\nproject={sm}\nkind=secondmate\nmode=secondmate\nharness=claude\nhome={sm}\n')
    (sm/'state/child.meta').write_text('kind=ship\n')
    out=run(['bash','bin/fm-control.sh','mate','dormant'],1);assert 'still has in-flight work' in out
    (sm/'state/child.meta').unlink()
    run(['bash','bin/fm-control.sh','mate','dormant']);assert (L/'state/mate.dormant').is_file()
    run(['bash','bin/fm-control.sh','mate','dormant']);shutil.copyfile(L/'state/mate.dormant',E/'dormant-record.txt')
    # Watch a local status event, then present and acknowledge its durable row.
    (L/'state/probe.status').write_text('blocked [key=release]: synthetic release approval required\n')
    env.update(FM_POLL='1',FM_SIGNAL_GRACE='1',FM_HEARTBEAT='999999',FM_SUPERVISION_HOST_OFF='1')
    out=run(['bash','bin/fm-watch.sh'],timeout=25);assert 'signal:' in out or 'heartbeat:' in out
    out=run(['bash','bin/fm-wake-drain.sh'],expected=None); assert 'synthetic release approval' in out
    shutil.copyfile(L/'state/.wake-queue',E/'wake-queue.txt')
finally:
    run(T+['kill-server'],expected=None)
    (E/'runtime.log').write_text('\n'.join(logs))
