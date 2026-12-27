# A coding agent in a terminal: found by its process, and told by its hook.
OPTIONS = dict(settings=dict(agentStatus=True, agentIcons=True))
shell_command()
put("bin/claude", f"""#!/bin/bash
while read -r state < {HOME}/tell; do echo '{{"session_id":"one"}}' | /home/tree/hooks/agent-hook $state; done
""", 0o755)
os.mkfifo(HOME + "/tell")
def tell(state): put("tell", state + "\n")
start(); goto(1)
until(lambda: shows("AgentBadge"), False)
window("foot", 1, "Claude", run=(HOME + "/bin/claude",)); window("htop", 1)
agent = 'dock.agentSummary(dock.windows.filter(w => w.key === "foot"))'
until(lambda: run(agent)["agent"], "claude"); assert run(agent)["state"] == ""
tell("working"); until(lambda: run(agent)["state"], "working"); sleep(.3); picture("working")
tell("waiting"); until(lambda: run(agent)["state"], "waiting"); sleep(.3); picture("waiting")
# Done is a mark until its window has been looked at.
tell("done"); until(lambda: run(agent)["state"], "done"); picture("done")
click(app("foot")); until(focused, "Claude"); until(lambda: run(agent)["state"], "")
# The badge goes with the agent.
goto(2); tell("working"); until(lambda: run(agent)["state"], "working")
until(lambda: shows("IconStack", agentState="working") and shows("AgentBadge", state="working"))
# The preview adds one live badge for the terminal and none for htop.
point(spot("Section", ws=1))
until(lambda: shows("Preview", ws=1))
until(lambda: len(rects("AgentBadge", state="working")), 2)
tell("waiting"); until(lambda: len(rects("AgentBadge", state="waiting")), 2)
away(); until(lambda: not shows("Preview"))
started[-2].terminate(); until(lambda: run("Object.keys(dock.windows).length"), 1)
until(lambda: shows("AgentBadge"), False)
# Turned off, nothing is loaded.
save(agentStatus=False, agentIcons=False, autohide="off", onboardingSeen=True); sleep(.4)
assert run('dock.agentSummary(dock.windows)')["agent"] == ""
