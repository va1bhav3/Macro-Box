# Test A: macOS virtual machine

Goal: find out whether Roblox (Bee Swarm Simulator) and Revolution run inside a macOS VM on your Mac. If they do, the macro gets a fully separate computer and can never touch your mouse or keyboard.

Do this one last. It takes 1 to 2 hours, mostly downloading, and needs about **60 GB free disk space** (check: Apple menu > System Settings > General > Storage).

## Setup (about 1 hour, mostly waiting)

1. Install **UTM** (free) from https://mac.getutm.app
2. In UTM: **Create a New Virtual Machine > Virtualize > macOS 12+**.
3. Leave the install image blank so UTM downloads the latest macOS it supports.
4. Hardware: **Memory 6144 MB**, **CPU cores 4**. Disk: **64 GB**.
5. Finish, start the VM, and click through macOS setup. Skip the Apple ID for now.

## The actual test (10 minutes)

1. Inside the VM, open Safari, go to roblox.com, log into an **alt account**, install Roblox.
2. Join Bee Swarm Simulator.
3. Write down exactly what happens:
   - Error like "Roblox cannot run inside of a virtual machine"? Screenshot it. (That ends Test A.)
   - Game loads? Note how smooth it feels and whether you can walk around.
4. If the game runs: install Revolution inside the VM and start it.
5. Click back to your own desktop and use your Mac normally for 10 minutes. Did the macro keep running? Did your Mac feel slow? (Activity Monitor > Memory tab: is "Memory Pressure" green, yellow or red?)

## Clean up

If Test A fails, delete the VM in UTM (right click > Delete) to get the disk space back.
