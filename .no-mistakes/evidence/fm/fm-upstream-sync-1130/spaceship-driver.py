import pathlib, subprocess, os, time, html
root=pathlib.Path.cwd(); lab=root/'.u'; evidence=pathlib.Path('~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ')
subprocess.run(['bash','bin/fm-lab-home.sh','create',str(lab)],check=True)
(lab/'tmux').mkdir(); (lab/'agent').mkdir()
(lab/'config/calm').write_text('on\n');(lab/'config/calm-ship').write_text('spaceship\n')
env={'PATH':os.environ['PATH'],'HOME':str(lab),'FM_HOME':str(lab),'PI_CODING_AGENT_DIR':str(lab/'agent'),'TMUX_TMPDIR':str(lab/'tmux'),'TMPDIR':str(root/'.test-phase/tmp'),'TERM':'xterm-256color'}
cmd=['tmux','-L','fm-lab']
def tm(*args):return subprocess.run(cmd+list(args),env=env,capture_output=True,text=True,check=True).stdout
try:
 tm('new-session','-d','-s','primary','-x','120','-y','35','-c',str(root),'-e',f'FM_HOME={lab}','pi --offline --approve --no-extensions --no-mcp --no-skills --no-context-files --no-prompt-templates --no-themes -e '+str(root/'.pi/extensions/fm-calm.ts'))
 frames=[]
 for i in range(50):
  time.sleep(.2)
  screen=tm('capture-pane','-p','-t','primary')
  if '|^|' in screen or '(|)' in screen: frames.append(screen)
  if len(frames)>=2 and frames[-1]!=frames[0]: break
 print('Captured spaceship frames:',len(frames))
 print(screen)
 assert frames,'Real Pi did not render idle spaceship'
 evidence.joinpath('spaceship-terminal.txt').write_text(frames[-1])
 evidence.joinpath('spaceship-terminal.html').write_text('<!doctype html><meta charset="utf-8"><title>Live Pi spaceship capture</title><body style="background:#161616;color:#eee;margin:24px"><p>Actual Pi terminal capture: Calm spaceship enabled, idle; no model request.</p><pre style="font:14px/1.35 monospace">'+html.escape(frames[-1])+'</pre>')
finally:
 p=subprocess.run(cmd+['kill-server'],env=env,capture_output=True,text=True)
 print('Private tmux shutdown exit:',p.returncode)
