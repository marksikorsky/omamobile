# Camera start kill hang: catch the stuck task's stack (plan from the camera thread, 2026-12-23)

Seen 2026-12-23 20:53Z: a stop signal that reached omacam 1.5 s after its start, right at
`gs201-csis 1c040000.csis: LoCH 0 on`, left a task stuck in the kernel (no
`link 0 after soft reset` line, normally ~7 ms later); the kernel and userspace lived 8 s more,
then the watchdog reset the phone. The signal was SIGTERM from systemctl stop, then KILL.

Risk: one watchdog reboot, the phone comes back by itself. Run on tfp, normal boot, under k-guard.
Do it in a boot where the modem unit is masked and was never started (so an unclean end does not
count against the modem bring-up latch); clean reboots before and after.

1. `sysctl kernel.sysrq=1`; an SSH session from the Mac with `cat /dev/kmsg` into a file; if
   systemd's RuntimeWatchdog is on, turn it off for the test.
2. First without omacam and the GPU: in the background
   `cam -c 1 -s role=viewfinder,width=2032,height=1536 --capture=300`; a script reads /dev/kmsg and
   on the line `LoCH 0 on` at once sends `kill -TERM` to cam, 2 s later `kill -KILL`.
3. Right after TERM, a loop every 0.2 s for 8 s: for every tid in /proc/PID/task write comm,
   State, wchan and stack into /var/log/omamobile/kill-hang-N.txt with sync, and copy to the SSH
   stdout; the same for PID 1. 2 s after KILL: `echo w` and `echo l` into /proc/sysrq-trigger.
4. If cam exits cleanly 5 times of 5, repeat with omacam the same way (then it is the app/GPU side).
5. Send the stuck task's stack and the sysrq-w output. Say whether it reproduces with TERM at a
   random moment 0.5-2.5 s after the start or only exactly at `LoCH on`.
