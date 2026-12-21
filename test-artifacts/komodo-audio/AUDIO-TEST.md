# komodo: louder speakers and a microphone check (runbook, 2026-12-21)

For the thread that has the phone. Mark's ears are needed in steps 3-5 and 7.
Everything here is reversible without a reboot except step 6 (one reboot).

## Why the speakers are quiet

The installed profile (omamobile-device-komodo 0.0.6-0.0.9,
`/usr/share/alsa/ucm2/Google/komodo/HiFi.conf`) deliberately runs the
amplifiers with the DSP bypassed (`PCM Source ASP`) at Digital 657 (-20 dB)
and Analog 3 (top) / 6 (bottom). Stock komodo (`vendor/etc/mixer_paths.xml`)
runs 817 / 17 through Cirrus' protection firmware. So we are about 34 dB
(top) and 31 dB (bottom) under stock: nothing is broken, it is the bring-up
floor.

Target of this runbook = the "media" stage the Pixel 7 Pro and 8 Pro use daily:
protection firmware loaded (PCM Source DSP), Digital 737, Analog 10 bottom / 8
top. That is +14 dB (bottom) and +17 dB (top) over today, still ~10 dB under
stock. Stock's 817/17 needs this phone's factory calibration (persist
speaker.cal) applied first: a later stage, not here.

New profile: omamobile fork, branch `claude/project-thread-iyg7qu`, commit
be42e46b (device-komodo 0.0.10); the same file is
`/mnt/project-files/komodo-audio/HiFi.conf`.

Safety for every sound step: phone on a table, tone 1 kHz at -20 dBFS for 2 s
first, then music at most 30 s per step at moderate PipeWire volume, no bass
test tracks. Stop on: any `cs35l41` error in dmesg (short, over temperature,
boost/LBST, DSP), crackle/distortion, or the AoC going offline. Rollback for
any stop: step R.

## 0. Read-only inventory (no sound)

```sh
uname -r
pacman -Q omamobile-device-komodo omamobile-audio 2>&1
cat /proc/asound/cards
C=$(awk '/komodo-aoc|aoc-snd/ {print $1; exit}' /proc/asound/cards); echo card=$C
amixer -c $C cget name='Top Digital PCM Volume'; amixer -c $C cget name='Top Analog PCM Volume'
amixer -c $C cget name='Bottom Digital PCM Volume'; amixer -c $C cget name='Bottom Analog PCM Volume'
amixer -c $C cget name='Top PCM Source'; amixer -c $C cget name='Bottom PCM Source'
amixer -c $C controls | grep -c -i 'DSP1'          # firmware controls present?
amixer -c $C cget name='Top DSP1 Firmware' 2>&1 | tail -2
cat /sys/module/snd_soc_cs35l41/parameters/boost_en 2>&1
ls -l /lib/firmware/cirrus/ 2>&1
sha256sum /usr/share/alsa/ucm2/Google/komodo/HiFi.conf
ls /etc/modprobe.d/ /usr/lib/modprobe.d/ | grep -i -E 'komodo|audio|cs35'
# as the desktop user:
wpctl status | sed -n '/Audio/,/Video/p'
wpctl get-volume @DEFAULT_AUDIO_SINK@
wpctl get-volume @DEFAULT_AUDIO_SOURCE@
dmesg | grep -i -E 'cs35l41|aoc: firmware|wm_adsp|cs_dsp' | tail -20
```
Report all of it. If the PipeWire sink volume is well under 1.00, note it
(part of "quiet" may be that). Do NOT read `speaker.cal` or print CAL_* values.

## 1. Install the protection firmware (files only, no sound)

From Mark's own factory image, already on the Mac:
`~/komodo-work/firmware/vendor-firmware/` (stock build CP4A.261105.040.A1).
sha256 on the Mac:

| stock file | install on phone as | sha256 |
|---|---|---|
| cs35l41-dsp1-spk-prot.wmfw | /lib/firmware/cirrus/cs35l41-dsp1-spk-prot-komodo.wmfw | e56c28f6ca94f35d2162d707dabfec8480d0c9ca6d95a6322524aadff7c0c397 |
| cs35l41-dsp1-spk-prot.bin (top amp, cs0) | /lib/firmware/cirrus/cs35l41-dsp1-spk-prot-komodo-top.bin | e5f7b89cc2a7b4e5f1099191ff47d95da51f33c10cc10554482d23f02a4b22f9 |
| R-cs35l41-dsp1-spk-prot.bin (bottom amp, stock "R") | /lib/firmware/cirrus/cs35l41-dsp1-spk-prot-komodo-bottom.bin | 1fe5add63e25ad29b869aa4e502c0fb436ef7772aacdaaeba89a6926f06f5379 |

Names: mainline wm_adsp asks for `cirrus/<part>-dsp1-spk-prot-<subsystem-id>-<lowercase prefix>`,
DT has `cirrus,subsystem-id = "komodo"` and prefixes Top/Bottom. Never install an
unsuffixed .bin. Never commit these files anywhere.
Check: `sha256sum /lib/firmware/cirrus/cs35l41-dsp1-spk-prot-komodo*`.
Rollback: delete the three files.

## 2. Switch to the new profile (still no sound)

```sh
cp /usr/share/alsa/ucm2/Google/komodo/HiFi.conf /root/HiFi.conf.0.0.9   # backup
install -m644 HiFi.conf /usr/share/alsa/ucm2/Google/komodo/HiFi.conf     # the new file
# as the desktop user:
systemctl --user restart wireplumber pipewire pipewire-pulse
```
Then immediately, before anything plays, drop to a low start level:
```sh
amixer -c $C cset name='Top Digital PCM Volume' 657;    amixer -c $C cset name='Top Analog PCM Volume' 3
amixer -c $C cset name='Bottom Digital PCM Volume' 657; amixer -c $C cset name='Bottom Analog PCM Volume' 6
amixer -c $C cget name='Top PCM Source'; amixer -c $C cget name='Bottom PCM Source'   # expect DSP
amixer -c $C cget name='Top DSP1 Preload Switch'; amixer -c $C cget name='Bottom DSP1 Preload Switch'  # on
dmesg | grep -i -E 'cs35l41|wm_adsp|cs_dsp|DSP1' | tail -20   # firmware loaded, no errors
wpctl status | sed -n '/Audio/,/Video/p'                       # speaker + mic sinks/sources present
```
Pass: both sources DSP, firmware loaded for Top and Bottom (wm_adsp lines name
the -komodo files), no error. Stop: firmware not found / DSP error / the
speaker sink missing -> step R, report dmesg.

## 3. First sound through the DSP, at today's level (Mark listens)

Tone (no sox needed):
```sh
python3 - <<'P'
import math,struct,wave
w=wave.open('/tmp/t1k.wav','wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(48000)
a=int(32767*0.1)  # -20 dBFS
w.writeframes(b''.join(struct.pack('<hh',int(a*math.sin(2*math.pi*1000*i/48000)),int(a*math.sin(2*math.pi*1000*i/48000))) for i in range(96000)))
P
pw-play /tmp/t1k.wav
```
Ask Mark: both speakers (top earpiece grille and bottom) play, clean, about the
same loudness as before. Then while a stream plays, read status only:
```sh
amixer -c $C controls | grep -i -E 'CAL_SET_STATUS|CSPL_STATE|HALO_STATE' 
amixer -c $C cget name='<each of those>'
```
(expect the firmware running; CAL_SET_STATUS 1 = default calibration, fine here).
dmesg must stay clean.

## 4. Step up to the media stage (Mark listens at each step)

Each step: set, play the tone, then 20-30 s of normal music at PipeWire 60-70 %,
check dmesg. Go to the next only if clean.

| step | Bottom dig/ana | Top dig/ana |
|---|---|---|
| a | 697 / 8 | 697 / 5 |
| b | 737 / 10 | 737 / 6 |
| c | 737 / 10 | 737 / 8 (= profile default) |

```sh
amixer -c $C cset name='Bottom Digital PCM Volume' 697; amixer -c $C cset name='Bottom Analog PCM Volume' 8   # etc.
```
Hard ceilings: Digital never above 737, Analog never above 10 (driver caps 10
anyway). Do not touch boost, CAL_* or any other DSP control.
Record which step Mark is happy with; if he stops below c, tell me the values
and I lower the profile.

## 5. PipeWire side
After step 4, with music: `wpctl set-volume @DEFAULT_AUDIO_SINK@ 1.0` and ask
Mark whether full volume is now loud enough and clean (30 s max).

## 6. Optional, one reboot: boost converter off (Mark listens before/after)

On the Pixel 7 Pro (AOC-PLAN C9j) the CS35L41 boost converter at analog <= 10
sits in its light-load regime, distorts and takes 8-11 dB off. The komodo
kernel has the same `boost_en` parameter (applied at probe, so a reboot).
Boost off means the amp runs from the battery voltage: lower ceiling, safe.
Only if after step 5 it still sounds quiet or harsh:
```sh
echo 'options snd_soc_cs35l41 boost_en=0' > /etc/modprobe.d/zz-komodo-cs35l41-boost.conf
# reboot (Mark's yes; stop the modem first per AGENTS.md), then:
cat /sys/module/snd_soc_cs35l41/parameters/boost_en   # N
```
Repeat step 3 tone + step 5 music, compare by ear. Rollback: delete the file, reboot.

## 7. Microphones (Mark speaks / claps ~30 cm away)

Stock komodo lists AoC mic ids 0 (bottom), 1 (back), 2 (top?) and records with
DC blocker + 22 dB soft gain. Record each alone, 5 s, with Mark counting aloud:
```sh
for L in '0,-1,-1,-1' '1,-1,-1,-1' '2,-1,-1,-1' '0,1,2,-1'; do
  amixer -c $C cset name='BUILDIN MIC ID CAPTURE LIST' $L >/dev/null
  echo "== list $L"; pw-record --channels 2 --rate 48000 /tmp/mic-${L//,/_}.wav & P=$!; sleep 5; kill -INT $P; wait $P 2>/dev/null
  python3 - /tmp/mic-${L//,/_}.wav <<'P'
import sys,wave,struct,math
w=wave.open(sys.argv[1]);n=w.getnframes();ch=w.getnchannels();d=w.readframes(n)
s=struct.unpack('<%dh'%(len(d)//2),d)
for c in range(ch):
  x=s[c::ch]; pk=max(abs(v) for v in x) or 1; rms=math.sqrt(sum(v*v for v in x)/len(x)) or 1
  print(f'ch{c}: peak {20*math.log10(pk/32768):.1f} dBFS, rms {20*math.log10(rms/32768):.1f} dBFS')
P
done
amixer -c $C cset name='BUILDIN MIC ID CAPTURE LIST' 0,1,2,-1
```
Also check `wpctl get-volume @DEFAULT_AUDIO_SOURCE@` is 1.00. Then play one
recording back to Mark (`pw-play /tmp/mic-0_1_2_-1.wav`) and ask if it is clear.
Expect: speech peaks around -20..-6 dBFS; silence/near -90 = that mic id is
dead or wrong. If listing 1 or 2 takes the AoC down (audio services -517,
"aoc offline" in dmesg) -> stop, reboot needed (Mark's yes), report; profile
goes back to mic 0 only.
Report: the numbers per list, and Mark's verdict.

## R. Rollback (any time)
```sh
install -m644 /root/HiFi.conf.0.0.9 /usr/share/alsa/ucm2/Google/komodo/HiFi.conf
systemctl --user restart wireplumber pipewire pipewire-pulse   # as the user
amixer -c $C cget name='Bottom Analog PCM Volume'              # back to 6 when the speaker is active
```
A DSP that misbehaves resets with the rollback (DSP bypassed again); if an amp
errors persist, reboot (Mark's yes).

## 8. Factory calibration (prep for louder than media; no level change)

Package 0.0.12 (branch `claude/project-thread-iyg7qu`, 23900b6a = 0.0.11 NFC +
calibration) adds `omamobile-komodo-speaker-cal`: the Pixel 8 Pro script
(ran there 2026-11-27/29) renamed. It reads `persist:/audio/speaker.cal` with
`dump.f2fs` only while persist is read-only and unmounted (never writes it,
never changes the ro flag), checks both records, and writes CAL_* into the
driver's cache; the DSPs take it at their next start. Values are never logged:
do not print them.

Needs: `f2fs-tools` installed (`command -v dump.f2fs`), step 2 done, no speaker stream.
WirePlumber keeps the speaker PCM open, so stop the user's audio first:
```sh
# as the desktop user
systemctl --user stop wireplumber pipewire-pulse pipewire pipewire.socket pipewire-pulse.socket
# root
blockdev --getro /dev/$(basename $(dirname $(grep -l '^PARTNAME=persist$' /sys/class/block/*/uevent)))   # must print 1
omamobile-komodo-speaker-cal; echo rc=$?       # expect "factory calibration handed to both DSPs", rc 0
# as the user
systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber
pw-play /tmp/t1k.wav &                          # a stream starts the DSPs
sleep 1; omamobile-komodo-speaker-cal check     # expect CAL_SET_STATUS 2 on Top and Bottom
```
Pass: check reports 2 on both; dmesg clean; Mark: same sound as before (the
calibration alone changes nothing audible at these levels).
Then CSPL coil temperature during 30 s of music at the step-4c levels (read only):
`amixer -c $C controls | grep -i -E 'TEMP|CSPL_STATE'` and cget those for Top/Bottom.
Report the names and values (temperatures are not private).
Stop/rollback: the script undoes its own partial writes; a reboot clears all
CAL_* writes. Do NOT enable the unit yet; I decide that from the result.
Note: record 0 is assumed Top (as on the 8 Pro). A swap would show as the two
temperature estimates sitting several degrees apart at rest; report both.
