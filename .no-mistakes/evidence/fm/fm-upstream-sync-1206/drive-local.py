import os, subprocess as s, pathlib as p, json, time, shutil
R=p.Path.cwd(); E=p.Path('~/.no-mistakes/evidence/01M96VGEW4GTKRS1NBFYPGV8YV'); H=R/'.live-test'
H.mkdir(exist_ok=True)
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','TASKS_AXI','NO_MISTAKES','HERDR','REX_')) and k not in ('TMUX','TMUX_PANE','GIT_DIR','GIT_WORK_TREE','CODEX_HOME','CLAUDE_CONFIG_DIR')}
for d in ['user','tmp','config','data','state','projects']: (H/d).mkdir(exist_ok=True)
env.update(HOME=str(H/'user'), TMPDIR=str(H/'tmp'), FM_HOME=str(H), FM_ROOT_OVERRIDE=str(R), FM_STATE_OVERRIDE=str(H/'state'), FM_CONFIG_OVERRIDE=str(H/'config'), FM_DATA_OVERRIDE=str(H/'data'), FM_PROJECTS_OVERRIDE=str(H/'projects'), GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL='/dev/null', FM_BACKEND='tmux', FM_CREW_STATE_NO_FORGE='1', NM_HOME=str(H/'nm'))
log=[]
def run(args, expect=0, extra=None, stdin=None, timeout=30):
    e=env.copy(); e.update(extra or {})
    z=s.run([str(x) for x in args],env=e,text=True,input=stdin,stdout=s.PIPE,stderr=s.STDOUT,timeout=timeout)
    log.append('$ '+ ' '.join(map(str,args))+'\n'+z.stdout+f'\n[exit {z.returncode}]\n')
    (E/'local-cli.log').write_text('\n'.join(log))
    if expect is not None: assert z.returncode==expect,log[-1]
    return z.stdout
try:
    # Real freshness CLI: opt-out, fresh, stale, missing and future timestamp contracts.
    report=H/'report.md'; report.write_text('| item | checked_at |\n|---|---|\n| release | 2000-01-01T00:00Z |\n')
    assert run(['bash','bin/fm-ask-freshness.sh',report])==''
    (H/'config/fm-ask-freshness').touch()
    from datetime import datetime, timezone, timedelta
    for label,offset,code in [('fresh',-60,0),('stale',-10800,1),('future',3600,1)]:
        stamp=(datetime.now(timezone.utc)+timedelta(seconds=offset)).strftime('%Y-%m-%dT%H:%M:%SZ')
        report.write_text(f'| item | checked_at |\n|---|---|\n| {label} | {stamp} |\n')
        run(['bash','bin/fm-ask-freshness.sh',report],code)
    report.write_text('| item | owner |\n|---|---|\n| undated | tester |\n')
    run(['bash','bin/fm-ask-freshness.sh',report],2)
    # Generated public brief output, with stock Bash 3.2 and mode refusal.
    run(['/bin/bash','bin/fm-brief.sh','probe','demo','--mode','local-only'])
    brief=H/'data/probe/brief.md'; shutil.copyfile(brief,E/'generated-brief.md')
    assert 'Delivery contract: mode=local-only' in brief.read_text()
    run(['/bin/bash','bin/fm-brief.sh','invalid','demo','--mode','local-only','--closes','12'],1)
    # Real tasks backend + sweep, no fake task or process implementations.
    (H/'.tasks.toml').write_text('backend = "markdown"\n[markdown]\npath = "data/backlog.md"\ndone_keep = 10\n')
    (H/'data/backlog.md').write_text('# Backlog\n\n## In flight\n\n## Queued\n\n## Done\n')
    for id in ['ready','held','lost']:
        run(['bash','bin/fm-tasks-axi.sh','add',id,'Synthetic '+id,'--kind','ship','--repo','demo'])
    run(['bash','bin/fm-tasks-axi.sh','hold','held','--kind','captain','--reason','Choose release date'])
    run(['bash','bin/fm-tasks-axi.sh','start','lost'])
    out=run(['bash','bin/fm-progress-sweep.sh','--all'])
    assert 'orphan\tready\tqueued-ready' in out and 'orphan\tlost\tno-task-record' in out and 'orphan\theld' not in out
    shutil.copyfile(H/'data/backlog.md',E/'synthetic-backlog.md')
    # Execute actual tracked hook commands with a task marker: all must be inert.
    def commands(v):
        if isinstance(v,dict):
            if v.get('type')=='command': yield v['command']
            for x in v.values(): yield from commands(x)
        elif isinstance(v,list):
            for x in v: yield from commands(x)
    before=sorted(str(x.relative_to(H)) for x in H.rglob('*'))
    for reg in ['.claude/settings.json','.codex/hooks.json','.cursor/hooks.json','.grok/hooks/fm-primary-turnend-guard.json']:
        for command in commands(json.loads((R/reg).read_text())):
            assert run(['bash','-c',command],extra={'FM_TASK_ID':'synthetic-worker','CLAUDE_PROJECT_DIR':str(R),'CURSOR_PROJECT_DIR':str(R),'GROK_WORKSPACE_ROOT':str(R)},stdin='{"source":"startup"}').strip() in ('','{}')
    after=sorted(str(x.relative_to(H)) for x in H.rglob('*'))
    assert before==after, 'worker hooks mutated isolated home'
    log.append('Worker-marked real registered commands produced no output and no home mutations.\n')
finally:
    (E/'local-cli.log').write_text('\n'.join(log))
