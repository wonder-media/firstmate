from pathlib import Path
import os, subprocess, json
root=Path.cwd(); lab=root/'.fm81-validation/lab4'
evidence=Path('~/.no-mistakes/evidence/01M8NNH2HB372NZYFH84HR4MP6')
env={k:v for k,v in os.environ.items() if not k.startswith(('FM_','TASKS_AXI_','TREEHOUSE_'))}
subprocess.run(['bin/fm-lab-home.sh','create',str(lab)],check=True,env=env)
child=root/'.fm81-validation/mate4'; child.mkdir()
for p in ['state','data','config','projects','.claude','.opencode/plugins']:(child/p).mkdir(parents=True,exist_ok=True)
(child/'.fm-secondmate-home').write_text('localmate\n')
settings='{"permissions":{"allow":["Bash(echo fixture)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo user-hook"}]}]},"env":{"KEEP":"yes"}}\n'
(child/'.claude/settings.local.json').write_text(settings)
os.link(child/'.claude/settings.local.json',lab/'settings-witness.json')
(child/'.opencode/plugins/user.js').write_text('// user plugin\n')
for p in [child/'.fm-busy-stop',child/'.opencode/plugins/fm-busy-state.js',lab/'state/localmate.claude-settings.json',lab/'state/localmate.pi-ext.ts',lab/'state/localmate.omp-ext.ts']:p.write_text('synthetic prior lifecycle wiring\n')
(lab/'state/localmate.pi-ext.ts').unlink()
(lab/'state/localmate.pi-ext.ts').mkdir()
(lab/'state/localmate.pi-ext.ts/blocked').write_text('unexpected directory must be reported')
(lab/'state/localmate.meta').write_text(f'window=fm-lab-teardown:fm-localmate\nendpoint_task_id=localmate\nbackend=tmux\nworktree={child}\nproject={child}\nhome={child}\nkind=secondmate\nmode=secondmate\nharness=codex\nspawn_gen=s-fixture\n')
(lab/'state/other.claude-settings.json').write_text('other task must survive\n')
(lab/'os-home').mkdir()
env.update(FM_HOME=str(lab),HOME=str(lab/'os-home'),XDG_STATE_HOME=str(lab/'xdg-state'),XDG_CONFIG_HOME=str(lab/'xdg-config'),TMPDIR=str(root/'.fm81-validation'),TMUX=str(root/'.fm81-s')+',0,0',GIT_CONFIG_NOSYSTEM='1',GIT_CONFIG_GLOBAL='/dev/null')
sock=str(root/'.fm81-s')
subprocess.run(['tmux','-S',sock,'new-session','-d','-s','fm-lab-teardown','-n','keeper','sleep 120'],check=True)
subprocess.run(['tmux','-S',sock,'new-window','-t','fm-lab-teardown','-n','fm-localmate','sleep 120'],check=True)
p=subprocess.run([str(root/'.fm81-validation/product/bin/fm-teardown.sh'),'localmate'],env=env,capture_output=True,text=True,timeout=90)
(evidence/'live-removal-failure.log').write_text(p.stdout+p.stderr+f'\nexit={p.returncode}\n')
print(p.stdout+p.stderr);print('exit=',p.returncode)
manifest={'exit':p.returncode,'child_home_exists':child.exists(),'current_task_settings_exists':(lab/'state/localmate.claude-settings.json').exists(),'pi_extension_exists':(lab/'state/localmate.pi-ext.ts').exists(),'omp_extension_exists':(lab/'state/localmate.omp-ext.ts').exists(),'other_task_settings':(lab/'state/other.claude-settings.json').read_text(),'original_settings_inode_content':(lab/'settings-witness.json').read_text()}
(evidence/'live-removal-failure-state.json').write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps(manifest,indent=2))

subprocess.run(['tmux','-S',sock,'kill-server'],check=True)
