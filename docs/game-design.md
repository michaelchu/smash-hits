# Playing Smash Hits

An elevated camera shows the whole court. Move early enough to get behind the shuttle. A deep clear buys recovery time. A drop pulls a deep opponent forward. A smash rewards arriving early enough to meet a high shuttle.

## A singles match

1. Choose **Play singles** and set the format, style and difficulty. Space serves high or accepts the opponent’s service. When serving, K starts short. Aim into the diagonal box using the arrows.
2. Move with WASD. Hold Shift to sprint. For a low return just out of reach, steer toward it and swing to [lunge](movement.md). Hold Left or Right to aim laterally, or release both for the centre.
3. Tap **Space** to Hit or use a manual shot below. Aim at the moment you tap. Holding the key won’t repeat the swing. The shuttle must still come within reach at a legal height.
4. A net fault or a shot falling short awards the receiver a point. A glancing tape hit stays live if it crosses. A legal landing on the receiving side awards the hitter a point. The winner serves next after a brief pause. When a game ends, press Space to continue. R restarts the match.

Before the first serve of a singles friendly, C cycles through [five opponent styles](opponents.md), V sets Easy, Normal or Hard, and F changes the format. Each opponent has its own recovery position, serve mix and shot preferences. See the [service, scoring and line rules](rules.md).

## Shot choices

| Input | Action | Useful contact |
| --- | --- | --- |
| Space | Hit | Choose a return at contact based on height, position, speed, recovery and energy. |
| J | Clear or lift | A lower contact below 1.55 m produces a lift. |
| K | Drop or net shot | In the front 2 m, a contact below 1.95 m plays a soft net reply. |
| L | Smash or kill | Attack from 1.95 m or higher. A close putaway becomes a kill. |
| I | Drive | Strike from 1.15 m or above for a flatter, fast reply. |
| O | Slice | Brush a slower, short return from 1.80 m or above. Spin is approximated by placement and pace. |
| U, then Space or L | Jump smash | Brake before takeoff and meet a high return near the apex, about 0.30 seconds after jumping. Clean contact adds up to 16% speed and 3° of downward angle. Horizontal momentum carries through the jump. |

The legal window rises with your feet. A high shuttle needs a closer approach. Attacking from deep court can still clip the net. Get behind the shuttle, brake and hit from a balanced stance for control. Stretch, late timing, speed, fatigue and recovery affect accuracy. A pulled clear falls short, a rushed drop sits up and a poorly timed smash loses speed.

## Timing a Hit

At full speed, Space can be up to 150 ms early for a high shuttle and 175 ms for a lower one. Against a drop, slice or net shot you get 250 ms. Steer toward a low shuttle just out of reach to lunge. A lunge extends the window to 275 ms from the original tap. Manual strokes keep their 125 ms window, with J and K carried through a lunge.

Arrive early and brake to open up an attack. A balanced high contact produces a smash or forecourt kill. At shoulder height you can drive. At the net, a lower controlled touch plays a soft reply. A stretched, rushed or tired player clears or lifts. A very low lift close to the tape sacrifices depth to get over the net.

## A rally to try

Clear deep to the right and get behind the return. Move forward for the short reply and play a soft net shot left. If the CPU lifts its reply, recover deep, catch it high and smash right. The [keyboard replay](../tests/scene.gd) exercises this sequence from the default seed. Late or low attacks from deep court can strike the net even when a swing is allowed.

## Learning the timing

Take a short step toward centre after serving so you can cover a fast drive or smash on either side. The return guide uses the incoming flight to suggest where to put your feet.

- **MOVE HERE** marks a place under a high clear or slightly behind a lower interception. Start braking as you enter the ring.
- **GET SET** means you’re in position. Watch the ring fill as the shuttle approaches.
- **SPACE** and a shot name mean a tap now can connect. Green predicts an attack, yellow a soft net shot and orange a defensive reply. The preview can change as you move. Manual choices appear when their shorter window opens. You can also intercept outside the ring.
- **QUEUED** acknowledges a tap while the shuttle travels into reach. Keep your position steady. Changing direction can still cause a miss.

Choose **Settings → Return guide** from the main menu or pause menu. The game saves your choice on this Mac. In doubles, leave a serve for your partner when the prompt says **Partner receives**. Use [Training](training.md) to learn high contacts at half speed and [Instant replay](replay.md) to review arm position and line calls.

## Longer sessions and two-player play

The [World tour](progression.md) has three knockout events per season. In [doubles](doubles.md) the blue teammate covers the space you leave open. Both use the same shot physics, footwork and line rules as singles, with the doubles boundaries and service rotation applied in doubles. [Multiplayer](network.md) pairs two people in singles on one keyboard or a trusted local network.

## Current limits

Movement and contact depend on metres and seconds. Reach is a swept geometric model. The animated racket follows a resolved hit and cannot change it. Shots use tuned target depths and flight times. Flight models drag and tape contact in still air. The shuttle is enlarged for visibility. The stands are static, play uses a keyboard, and changing ends keeps the local team's view consistent. A network guest stays on the far side.
