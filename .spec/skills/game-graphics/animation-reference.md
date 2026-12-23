# Sprite Animation Deep Dive

## 2D Action Reference Search

For this user's 2D character work, search comparable 2D character actions first. Start with the project's actual viewpoint and equipment. Prefer native 2D skeletal examples or ordered sprite frames with readable character motion. A sprite-frame reference can guide a skeletal implementation.

For the ForestLegions / 异世界生活 prototype, the required primary-reference view is top-down or oblique 3/4 top-down. Lock the gameplay camera and character projection before searching. Confirm the source's actual view in its images or footage, including the visible top of the head, ground plane, depth and near/far occlusion. Include `俯视`, `斜俯视`, `top-down` or `isometric` in searches alongside the explicit action name. A side-scroller character action fails this project's primary-reference view check. Record it as excluded for full-motion implementation. A source can inform a specific supplemental detail only when that limited role is clear.

When a user approves a candidate action, continue to apply the project's established camera and visual constraints. Approval of a candidate alone does not authorize changing the target view. Record a changed viewpoint only when the user explicitly requests that change. Confirm viewpoint compatibility again before pose studies, implementation and delivery.

- Search the requested action by its explicit Chinese name and English equivalents, combined with `2D`, `sprite animation`, `sprite sheet`, `Spine`, or the relevant top-down / isometric view. For 旋风斩, include `旋风斩`, `回旋斩`, `whirlwind attack`, and `spinning slash`. Use general sword or spin searches to expand a documented search, while retaining the intended action in candidate review.
- Open and watch the actual character action before selecting it. Verify the body's turn, weapon path, grip, support and recovery in the source frames. For a horizontal whirlwind, confirm that the body and blade sweep around the character. A `Spin Attack` title alone does not establish this motion. Check the source independently of its labels.
- Prioritize matching action, 2D presentation and camera before choosing by attractive artwork. Keep the project's approved character design as the visual baseline. Record any weapon, grip or camera mismatch and what the source can actually inform.
- Consider 3D clips as supplemental studies after checking comparable 2D sources, or when the user explicitly requests them. Explain the specific movement being studied and the remaining 2D evidence needed. A shortage of 2D results does not make an unsuitable source pass the primary-reference gate.
- Deliver selected sources with the exact clip, frame range or labeled grid position and the detail they inform. Keep rejected candidates in research notes. When explaining a rejection to the user, mark it as rejected next to its link. If no source passes, state the missing evidence and stop at reference research.

## Action Production Gates

For this user, reference adoption first follows game-art-reference-search's final user selection gate: Terry screens and the main agent verifies evidence, then the user chooses. A technical pass does not authorize pose studies or production before that choice. Reuse an already explicit user selection without asking again.

When this user requires native 2D motion references, apply that skill's source check as well: hand-drawn/pixel cels or 2D skeletal animation; a 3D-rendered sprite sheet, a pixel filter, or a PNG/GIF output does not establish native 2D. Do not promote an unknown source or visibly 3D-rendered example into the main shortlist.

Apply these gates to new and substantially reworked character actions, including rigged, frame-drawn, and generated work. Advance only when the current check has observable evidence. Record the source and the relevant frame or time with each pass or failure.

1. **Verify the primary reference before making anything.** Open the approved visual baseline and play or step a complete motion source. The primary reference must match the intended action, viewpoint, equipment and grip. Ordered sprite frames or a readable clip can guide a skeletal implementation when they establish the required poses and transitions. Inspect native bones and equipment tracks when reusing a source rig or its curves, or when the user specifically requires a skeletal source. Record the reference's actual format independently of the implementation's animation driver. Record the source, exact frame range, playback timing, and visible anticipation, weight transfer, contact, follow-through, and return. A title, still image, or clip with a mismatch qualifies only as supporting material for a specific observable detail. Several supporting references cannot replace a qualifying primary reference. If no primary reference qualifies, stop at reference research. Report what is missing, leave the existing action in place, and wait for a usable reference. This stop applies to pose studies, rough trials, code, and asset generation. When the user provides the reference, verify it against the same criteria before resuming.
2. **Verify the key poses.** Confirm the character's actual rig and runtime entry. Compare a pose study or blocking pass against the source at corresponding phases. Check the supporting foot, body turn, attachment or grip, blade path, and which parts are in front. Resolve uncertainties with neighboring source frames. Keep identity-defining parts and proportions within the project's approved style.
3. **Verify the transitions.** Play the entire action at its intended speed and display size. Then step through every staging change, each altered neighboring pair, and the entry and exit. Check stance, attachment size, depth, timing, and recovery; use a clean playback if effects obscure any of these. If the body fails the intended motion, revise the pose or its timing before adding effects.
4. **Verify the running project.** Trigger the action through its normal input and scene. Check timing against visible contact, control lock and release, repeated use, cancellation, and the supported facing or speed changes. For skills, verify target order, eligibility, and how many times each target is affected. Capture the actual runtime, with the correct pose and source comparison available for review.
5. **Verify the delivery.** Have the independent review compare the actual reference and revised frames with the accepted visual baseline. Address material defects at the stage that introduced them and recheck affected neighboring frames and runtime behavior. Before handoff, open the delivered playback, test its frame controls if present, and identify remaining limits. A passing runtime test does not replace the source, pose, or motion checks.

## Handedness and Equipment Roles

- **Identify the character’s anatomical left and right before selecting a source.** Trace each visible shoulder through its elbow to its wrist, with the character’s facing and camera view established. Record the source frame or time and which hand holds, leads, supports, blocks, or releases at the ready pose, active phase, and recovery. Use neighboring clear frames to resolve occlusion. Mark a side unverified when the footage does not establish it. Mirroring the image changes screen direction. Track the same anatomical limb through the mirror.
- **Match side and role before tracing or retargeting.** Reuse a limb’s poses or curves only when its anatomical side, equipment, and role match the target across the phases being reused. Never drive the target right arm with the source left arm or assign a two-handed weapon’s support arm to a shield while keeping its old role. A mismatched or unverified source can inform timing, spacing, silhouette or footwork. Document what it informed and use separately authored motion or a verified source for the target hands.
- **二维道具转面。** 对照连续帧，先画关键姿势。平面旋转保持原形，绕握点转动。确有翻面时，按轮廓变化切换角度原画，用骨骼带动，必要时用局部网格表现透视。保留参考中的快速换姿，别按角度阈值硬镜像或整件压扁。关特效核对握点、轮廓和遮挡。
- **Verify the result at playback size.** Compare the source and candidate’s actual shoulder–elbow–wrist chains and equipment contacts through ready, action, and recovery. Check grip, draw order, and apparent hand changes in adjacent frames. For rigs, inspect the rendered silhouette and the bone overlay together. Record the source frames used, which curves or poses were reused, and which observations were visual reference only.

## Xubodang Motion Reference Gate

This gate applies before authoring any new or revised Xubodang character motion, including a first pose, a rough trial, and work using image generation, video, hand drawing or an existing rig. Apply the [action reference provenance gate](../pixel-game-reskin/references/video-reskin.md#动作参考准入) before studying or sending any source frames. Ground movement also requires [locomotion qualification](#ground-locomotion-qualification). Generated candidates, including approved clips and their derivatives, cannot establish an action reference. For this user's explicitly approved Xubodang sequential image-to-image route, follow the [appearance continuity workflow](../pixel-game-reskin/references/video-reskin.md#角色动作逐帧图生图) for the approved look and prior outputs; the current original frame remains the motion source.

1. Locate the action used by the project, then open and watch one complete, readable example of the same action. Search for the same character in the approved age, form and body type doing the same action first; apply the identity/form gate. Check the actual runtime binding and existing project-owned archives, then look for the matching form in a verifiable source. A child and adult with the same name, or a normal and transformed version, are not interchangeable. For direct reskinning of original motion frames, an unavailable matching source is a documented gap, not permission to recommend another age/form/character. Use a substitute only when the user explicitly chooses cross-character/form motion borrowing; record the approved scope and what it informs. A fallback still needs playable timing and matching action mechanics. Check role, camera, facing, support and handedness/equipment where relevant. For cyclic idle, check a complete cycle with the feet visible and find two matching loop phases.
2. Record the reference file or source URL, action name, and exact start/end timecodes or source frame IDs. Show the specific motion in a playable preview so the user can inspect it. Confirm it is the reference in use. A reference the user already designated counts once its exact segment has been located and checked. Where the reference remains uncertain or cannot be played/read, stop at reference research and state what is missing. Character art, a single standing frame, a description, and newly drawn pose studies do not establish a reference action.
3. After the reference is established, map the complete action in source order and review stance, hand contacts and occlusion. When the user authorizes direct use of the original frames, use those images as video inputs, with the approved design as identity input. A readable complete source can supply the original poses directly. Draw pose studies for unclear transitions or a requested redraw route. Keep the source frames, actual submitted frames and implementation frames on the shared review timeline. Keep the full reference clip separately playable on the same page. Check each stage before advancing; a generator or workflow fallback does not waive an earlier gate.

### Ground Locomotion Qualification

For Xubodang ground movement, verify the requested movement type before judging how well a redraw follows its source.

- Keep the user's target explicit: ground walk, ground run, grounded slide/dash and airborne dash are different actions. Choosing a game or its artwork does not select every motion in its sheet. Do not rename a running task to "forward dash" to make an unsuitable source pass.
- Watch a complete movement cycle or burst with its surrounding entry/exit and a readable ground plane. For walking/running, identify the supporting or landing foot, push-off, leg recovery and the next contact. A running stride can contain a normal airborne phase; one frame with both feet off the ground does not by itself disqualify it. Grounded slides/dashes may have little leg cycling, but need actual source evidence of their ground relationship and transitions rather than an assumed floor under the sprite.
- Sustained tucked/extended legs with both feet off the ground, no established contact transitions, and a held picture shifted up/down do not establish a ground-running cycle. Classify the observed flight/air-dash motion or leave the action unverified; do not call that gait evidence.
- Animation IDs and labels such as AIR 100, Run Fwd or Dash identify an author's implementation slots, not the visible movement type. A MUGEN adaptation can put an airborne pose in a running slot. Matching its sprite pixels to a game's sheet proves sprite provenance only, not native game timing, movement classification or suitability.
- Independent review must receive the original user target as well as the actual source, candidate and playback. Report **source suitability for that target** and **candidate fidelity to the source** separately. A faithful recolor of the wrong action fails the first check. Do not instruct the reviewer to ignore missing gait/contact evidence because the selected source lacks it. If the source fails, withdraw that candidate and stop its downstream generation; retain failed files with their status rather than silently relabeling them as another accepted action.

## Rigged stick figure costumes

1. Inspect the original prefab variant, joint paths, rest transforms, draw order, UVs, weight bindings and actual movement. Choose the closest dressed source by construction, coverage and deformation across poses. Sleeve length alone cannot decide the match. Compare the candidate with that specific outfit at identical times.
2. Keep the approved blank face, head, limb proportions and small feet. Reuse the source clothing meshes and weights. For a palette or trim change, work in the existing texture or material. Check each sleeve independently through shoulder turns and elbow overlap. Do not infer an extra neck item from a gap.
3. For a missing attachment, supply the corresponding source part or socket template first, then the approved design for appearance only. Generate one isolated transparent part. Match facing, coverage and openings. Exclude the body and unrelated pieces. Preserve the pivot, padding and scale. Test the actual part in the original skin or on its intended joint. Record the inputs, prompt, output and runtime path. Never substitute an image of a whole character for the skin.
4. Reuse compatible native clips. For new poses inspect the real action, plot the stick figure at key events and check support, foot angles, handedness and occlusion before driving the rig. Review the dressed result at playback size with and without the bone overlay and effects. Check joint continuity, hand contacts and loop boundaries. Reuse approved effects with their event timing.

## Xubodang Generate and Edit Workflow

This alternative applies only when the user expressly requests whole-character generation. It does not govern the default skeletal workflow.

When the user explicitly selects the reference-led video route, use [Muse's reference frames → video → selection → touch-up workflow](../sprite-gen/docs/muse-video.md#明确选用视频生成时的顺序). Do not turn each reference pose into a new character drawing before the video.

1. **Extract the original reference frames.** Complete the [motion reference gate](#xubodang-motion-reference-gate), locate the full action, and retain source frame IDs, order and exposures. Use the approved master for identity and the original action frames for movement.
2. **Generate the motion video.** Submit the same approved master followed by the ordered original reference images to Muse. Verify actual attachments and keep the prompt, submission record and downloaded original MP4. A pose-study or image-by-image route applies only when explicitly selected; unclear parts can use labeled supplementary studies.
3. **Select from the returned video, then touch up.** Review the full native clip, choose its complete usable action, and export the selected original and transparent frames. Record native frame IDs and exposure timing. Repair only the selected frames' identified contour, costume, equipment or occlusion issues against the master and neighbors. Preserve unrepaired copies and repair scope. Missing phases or wrong action mechanics return to a valid video, not invented repair poses. Align whole images with uniform scale and translation.
4. **Review the actual result.** Use [Animation Acceptance](#animation-acceptance) and the project's [unified animation preview](../pixel-game-reskin/references/video-reskin.md#统一网页预览). Synchronize source frames, submitted frames and the repaired selection. Give the complete reference and the untouched Muse clip independent players. Verify body identity, support, handedness, grip, contact, timing and the full entry/exit at game size. Distinguish native video errors from extraction and repair errors.
5. **Record actual status.** Separate reference input frames, generated original, selected output frames, repairs and acceptance. A task card or playable file is not final delivery. Report quota, refusal, queue failure or missing files without silently switching production routes. Preserve already approved actions when only the workflow is being corrected.

### Xubodang hand touch-up of AI sprite sequences (pending)

The Spartan charge trial used 11 individually generated drawings on 33 source ticks. Foot registration and the corrected back-facing shield passed isolated checks, but the user judged the motion unstable in playback. Treat this sequence as a comparison baseline. Matching the ground and helmet center cannot resolve frame-to-frame changes in the drawing.

1. **Test two short transitions before touching up the whole action.** Use 46.867–46.900 (lowering the spear) and 47.467–47.567 (release and turn). Keep the selected source frames, exposure times, camera and display scale from the baseline. Keep this trial's existing frame count and reuse its accepted image for a held pose. For new motion, follow [frame selection](../pixel-game-reskin/references/frame-selection.md).
2. **Touch up copies of the existing AI frames by hand.** Overlay each target with its neighboring accepted frame and the matching original frame. Use the approved master for proportions and colors, the neighbor for continuity, and the original frame for the intended movement. Hand-paint only the drifting edges or contacts, such as the neck seam, limb width, fist on the shaft, stowed shield edge, or planted sole. Keep the rest of each generated picture pixel-identical. At a real turn, use a checked reference for that facing and preserve the contour changes the turn requires.
3. **Compare all three versions before working on the full sequence.** Play the source, untouched AI sequence and touched-up sequence on the same clock at normal speed and game display size, then step through each repaired pair and its neighbors. Check head size, limb widths, sash and shield edges, the spear and grip offset, and the support-foot contact. Record the frame pair, what was repainted, and the observed change. Expand hand touch-up only after the trial visibly reduces drift and the user accepts it.

## Stick Figure Drawing

For Xubodang's direct-reference Muse route, the original action frames are the motion inputs. The drawing steps below apply when drawing or pose studies are actually selected; they are not a requirement to redraw clear reference frames before video generation. Perform targeted touch-up on selected video output frames under the [Muse workflow](../sprite-gen/docs/muse-video.md#明确选用视频生成时的顺序).

Before pose production, use the [character identity check](references/character-identity.md) when retaining an approved design. A new drawing method must first match an existing pose. Pose-line approval does not approve the dressed silhouette; verify the colored key drawings before expanding the sequence, then inspect both sides of runtime asset switches.

1. **Choose the style and motion references.** For Xubodang, complete the [motion reference gate](#xubodang-motion-reference-gate) before pose studies. Inspect the approved character design and the actual source frames. The design establishes proportions, limb thickness, costume and equipment. The source motion establishes weight, support, grip, occlusion and timing. Record the relevant frame or time for each key pose.
2. **Select frames, then hand-draw and verify a pose study for each selected frame.** Compare each study beside its source at the same phase, scale and ground. Draw the posture through the torso, hips and joints. Include shoulder–elbow–wrist paths, foot angle and contact, both hands and grip points, and the visible weapon or shield position. Mark uncertain or occluded segments with dashed lines. Reuse the same study for a held frame. Verify the studies in order before coloring them, posing the existing rig, or supplying them to a generator. Pure recolors, UI, backgrounds and standalone effects do not require pose studies.
3. **Set the body baseline before tracing clothes.** Use an approved frame with exposed limbs at a comparable angle. Align by anatomy and the ground rather than outer costume bounds. Draw the shoulder line, pelvis, joint positions and bare limb silhouettes first. Check that their projected lengths, widths and silhouette volume carry across adjacent frames where facing and depth stay stable. Estimate a hidden landmark from the same body at a nearby clear pose and test its continuity against both neighbors. An occlusion boundary is evidence about the overlap, rather than a new anatomical joint. Record the projected widths at corresponding stations such as mid-thigh, knee and calf, measured perpendicular to the local limb axis. Resolve hidden edges from that body profile and the nearest clear poses. Keep costume, armor, and held objects on separate drawing passes with explicit overlap edges. A skirt edge or a dark fold merged into a thigh is a costume cue; use the exposed body baseline for the leg beneath it.
4. **Draw the remaining complete poses on the source timeline.** Establish foot contacts and weight transfer first. Use the accepted masters and the body baseline for consistent proportions. Compare adjacent drawings with onion skin. Check the silhouettes with the costume pass hidden at the start, deepest bend and return, then check the dressed poses. Carry the same outline, color boundaries, scale and landmarks across poses for parts whose view and shape stay stable in the source. Reuse the same drawing for a held source pose. When generating a frame-for-frame redraw, use the same masters and matching ordered source poses.
5. **Review the exported cycle.** Play the full move at its intended speed and display size, then inspect the same phase, direction and scale of the source motion and the body and action baselines. Verify stance, limb width, clothing follow-through, grip and the return pose. Show the references actually used and distinguish uploaded images from visual checks. Report which images were generated, which poses were directly drawn, and any remaining differences. Use [Animation Acceptance](#animation-acceptance) for the synchronized review.

### Reuse the original rig

1. **Identify the driving skeleton before editing.** Record the actual prefab or rig and variant, named joint paths and parents, rest transforms, and the sprite/mesh-to-bone binding. Inspect how the source package switches appearances. A shared renderer, similar silhouette, or equal joint count does not establish that two versions use the same skeleton.
2. **Lock the character and bind pose.** With an existing rig, animate its original hierarchy and local pose. Preserve rest transforms, joint spacing and handedness. Keep the approved body and equipment shape, dimensions and silhouette. Learn the motion reference's joint directions, weight, grips and foot pitch. Keep short stick-figure shoes at the approved size as they turn around the ankle; use the reference to decide whether the heel, toe, or whole sole bears weight. Keep any necessary costume binding separate from the animation. Build a new rig or swap limbs only within explicit user scope.
3. **Verify the actual runtime path before delivery.** Compare the skeleton ID and paths, parents, rest transforms and binding data against the source. Pose and render with production code. Check shoe size and ground contact, both shoulder–elbow–wrist chains, each grip, and equipment attachment in the character render and its actual bone overlay. Label the action reference, source rig and displayed skin in the preview. If using a different rig or an overlay prototype, label it accurately. Fix any discrepancy before advancing from the first pose to the full animation.

### Drawing and motion checks from the reviewed skills

- **Shape and coverage.** Compare one matching pose to the approved artwork at display size. Check the exact silhouette of each hand and foot, its connection to the limb, the knee curve and the face opening before lighting. Use a few value groups to describe the large forms, soften edges where adjacent forms already read, and put outlines behind the garments or equipment that cover them. [Klad drawing guide](https://github.com/klad-app/klad/blob/main/docs/skill/drawing/SKILL.md)
- **Pose and timing.** Set the held poses and phase lengths from the actual motion. Preserve the source's pose boundaries, including a deliberate hard cut or a one-shot ending. For an original move with no prescribed timing, design the arcs and exposures to fit the intended action. [Character animation skill](https://github.com/codepawl/creator-generalist/blob/main/plugins/3d-generalist/skills/animate-characters/SKILL.md) · [2D frame-by-frame reference](https://github.com/codepawl/creator-generalist/blob/main/plugins/3d-generalist/skills/animate-characters/references/2d-frame-by-frame-and-cutout.md)

For raster drawing, see [Krita's animation and onion-skin workflow](https://docs.krita.org/en/user_manual/animation.html).

## Animation Acceptance

Apply [Handedness and Equipment Roles](#handedness-and-equipment-roles) when hands control the action. Choose the acceptance criteria from what the user asked the result to reproduce. For animation intended to match the source frame by frame, follow the tracing checks below, including when an image or video tool produces the frames. When the video may develop its own poses and timing, follow the independent-motion checks.

### Character-focused action preview

When the user asks to see a character action, use a close view of the actual animation as the default preview. Re-render the running action with a fixed review camera and a plain background when practical. A fixed crop can work if the full motion stays visible. Use the same facing, actor scale and ground anchor across versions. Leave enough room for the weapon and silhouette at both extremes. Keep the untouched full-viewport recording separately when it documents in-game readability, input or hit results.

Open the exact delivered preview at its rendered size and watch the full action there. At anticipation, contact and recovery, confirm that the grip, blade tip, supporting foot and facing are readable. If the surrounding scene makes those details hard to see, fix the preview before handoff. Where the chat supports media, include a short playable clip or loop directly in the reply. On an existing review page, preserve the confirmed track order, source pairings and transport controls.

### Shared timeline for animation reviews

Use the project's [unified animation preview](../pixel-game-reskin/references/video-reskin.md#统一网页预览). Choose a character and action on that page. Use one progress bar to scrub the related source, submitted and implementation frames together. Show each frame's native ID or timecode. A character model sheet can remain fixed.

For tracing, use the source timing and holds. For independent trials with different native timing, record the approved or preferred comparison clock and align the tracks by observed motion events, not by equal percentages of clip length. Keep all original frames reachable when stepping. In sparse input sequences show the last actual input until the next one, and label held or unavailable reference phases. Keep the untouched clips playable separately for native timing checks.

Before delivery, test the shared bar and both step directions on the actual preview at the start, a fast transition, contact, recovery, and the last frame. Verify each visible track and its recorded frame/time against the actual asset. A set of players that only start together is insufficient.

### Frame-for-frame tracing

1. **Set the comparison.** Assign the user's approved reference for each property, such as motion, character design or equipment. The motion reference defines source poses, transitions, holds, event timing and where the action ends. Play on one clock at matched facing, camera, scale and ground. Preserve each source frame ID and duration in the comparison.
2. **Check the same two frames in both tracks.** When the candidate appears to jump, inspect the same part across both corresponding source frames before judging. Preserve a cut, a big step, a camera change or a cloth flip when the reference does it. A missing, delayed or invented movement is a motion mismatch. Jitter is extra drift in position, width, outline, color or shape where the reference establishes stability. Compare floor contact in canvas coordinates and check the consistency of carried parts relative to the local joint, grip or attachment, accounting for the direction or turn shown in the reference.
3. **Fix the drawing and keep the timing.** Copy a held character drawing exactly across its exposure and layer independent events separately. Correct unstable areas against a shared approved drawing or redraw affected full poses with consistent volumes and anchors. Preserve the source order, holds, occlusion and boundaries. Add intermediate poses or a loop closure only if the approved motion or the user calls for them. A one-shot replay can hard cut back to its first pose.
4. **Record observable evidence.** For each flagged adjacent pair give the identifiers and part, the change in the source and the change in the candidate, then the diagnosis. Use onion skin or a pixel measurement when needed for small drift. Confirm actual silhouettes and contact points, and watch both tracks at the intended size and speed, then step all affected transitions. Note which playback or source views were unavailable.
5. **Require independent art review.** For this user's game animations, give a subagent the actual source cels, accepted style, final candidates, user-marked areas and synchronized playback. Ask it to compare corresponding transitions as in step 2, including holds and the ending, and record a verdict for each candidate. Review revisions at the affected transition and on both sides. A playback test or a smooth-looking candidate is insufficient evidence of a match to the reference.

### Independently generated video

1. Check the approved design and intended move. Inspect the final pixels for stable body proportions, silhouette, equipment and grip across the video’s own neighboring frames. Check weight transfer, ground contact, facing, and camera stability. Allow its own stride, poses and timing within the motion brief.
2. Watch at intended size and native speed. Select a complete action or a continuous loop between equivalent events in the native video. Record the native frame indices, exclusive end, and frame rate. Step through the selection with its neighboring source frames and check the loop seam.
3. Compare alongside source material at common scale and facing where practical. Retain the selected video’s native timing and show its timecodes. Review against its raw clip and approved design, and distinguish native motion or shape problems from extraction and playback changes.

## Animation Principles for Games

### Keyframes vs In-Betweens

**Keyframes** define the extreme poses of an action — the essential positions that communicate the movement. **In-betweens** (tweens) fill the gaps for smoothness.

For pixel art, work keyframe-first:
1. Draw the contact/extreme poses (keyframes)
2. Test the animation with just keyframes
3. Add in-betweens only where needed for readability
4. Remove frames that don't add information

### Timing and Spacing

Timing (how long each frame holds) matters more than frame count:

```
Even timing:    ●───●───●───●───●    (mechanical, robotic)
Ease-in:        ●─●──●───●────●      (accelerating — start of jump)
Ease-out:       ●────●───●──●─●      (decelerating — landing)
Ease both:      ●─●──●───●──●─●      (natural — most organic motion)
```

Use **hold frames** — frames displayed longer than others — to add weight and emphasis:
- Hold the anticipation pose 2–3 frames before a fast strike
- Hold the impact frame 1–2 extra frames on landing
- Hold the peak of a jump for 1 frame for floaty feel

### Frame Rate Guidelines

| Animation Type | FPS | Reasoning |
|---------------|-----|-----------|
| Idle | 4–6 | Slow, ambient; shouldn't distract |
| Walk | 8–10 | Natural walking cadence |
| Run | 10–15 | Faster without being frantic |
| Attack/VFX | 12–20 | Snappy, responsive game feel |
| UI animations | 15–30 | Smooth polish elements |

Different animations on the same character can run at different frame rates.

## Walk Cycle Anatomy

### 4-Frame Walk (Small Sprites)

```
Frame 1: Contact      Frame 2: Passing       Frame 3: Contact      Frame 4: Passing
(right foot forward)  (right foot passing)   (left foot forward)   (left foot passing)

  ○                     ○                      ○                     ○
 /|\                   /|\                    /|\                   /|\
 / \                   ||                     / \                   ||
L   R                  R L                   R   L                 L R
```

Key principles:
- **Contact pose**: Legs at widest extension, body at lowest point
- **Passing pose**: Weight on one leg, other leg passing, body at highest point
- The up-down bounce (2–3 pixels) sells the walk
- Arms swing opposite to legs
- Head bobs with the body — don't keep it static

### 6–8 Frame Walk (Larger Sprites)

Add in-between frames:
1. Contact (right forward)
2. Down/Recoil (body drops, absorbs step)
3. Passing (weight transfers)
4. Up/Reach (body rises, extends next step)
5. Contact (left forward)
6. Down/Recoil
7. Passing
8. Up/Reach

### Walk Cycle Checklist

- [ ] Body bobs up and down (not just legs moving)
- [ ] Arms swing opposite to legs
- [ ] Torso has subtle lean in movement direction
- [ ] Head follows body bob (not floating independently)
- [ ] Loops seamlessly (last frame flows into first)
- [ ] Works when mirrored for opposite direction

## Run Cycle

Run differs from walk in key ways:

| Aspect | Walk | Run |
|--------|------|-----|
| Contact | Always one foot on ground | Both feet leave ground (flight phase) |
| Body lean | Slight | Pronounced forward lean |
| Arm swing | Small | Exaggerated, bent arms |
| Bounce | 2–3 px | 3–5 px |
| Stride | Short | Long |

### Run Cycle Structure (6 Frames)

1. **Contact** — Front foot strikes ground, body compressed
2. **Push-off** — Back leg extends, body launches
3. **Flight up** — Both feet airborne, body at highest point
4. **Reach** — Front leg extends forward for next contact
5. **Contact** (opposite leg)
6. **Flight** (opposite side)

## Attack Animations

### Three-Phase Structure

Every attack needs three distinct phases:

```
ANTICIPATION (wind-up)  →  ACTION (strike)  →  RECOVERY (follow-through)
   2–3 frames               1–2 frames            2–3 frames
   Slow, builds tension      Fast, impactful        Returns to idle
```

**Anticipation**: Movement opposite to strike direction. Sword raised behind, fist pulled back.

**Action**: The actual strike. Keep this SHORT (1–2 frames) for snappy game feel. Use smear frames or motion trails.

**Recovery**: Follow-through after the hit. Can be shortened or cancelled for combo systems.

### Smear Frames

A smear frame stretches the weapon/limb across the arc of motion in a single frame, creating a motion blur effect:

```
Normal frames:    Smear frame:
  /                 ╱╱╱╱
 ○                 ○
```

Use smear frames for:
- Fast weapon swings
- Punch/kick arcs
- Projectile launches
- Rapid turns/dashes

### Hit Feedback

Reinforce attacks with visual feedback:
- **Hitstop**: Freeze both attacker and target for 2–5 frames on impact
- **Screen shake**: 1–3 pixel displacement for 3–5 frames
- **Flash white**: Target flashes white/bright for 1 frame
- **Knockback**: Target pushed away from hit direction
- **Particles**: Spawn impact sparks, slash trails, debris

## Idle Animation

The most-seen animation. Keep it subtle:

### Simple Idle (2–3 Frames)
- Frame 1: Base pose
- Frame 2: Slight chest expansion (1 px up) — breathing in
- Frame 3: Optional transitional frame back to base

### Detailed Idle (4–6 Frames)
Add personality: weight shifting, blinking, looking around, hair/cape sway.

Rules:
- Must loop seamlessly
- Should not be distracting during gameplay
- Play at 3–6 FPS (slower than other animations)
- Show character personality (warrior: weapon ready; mage: magic particles)

## Jump Animation

Jumps are often **pose-based** rather than frame-animated — the game state drives which pose is shown:

```
State: ASCENDING     → Show crouch/launch frame
State: PEAK          → Show stretched/reaching frame
State: DESCENDING    → Show falling/bracing frame
State: LANDING       → Show impact squash (2–3 frames, then idle)
```

Squash and stretch sells the jump:
- **Crouch before jump**: Character squashes down 1–2 pixels
- **Peak**: Character stretches 1–2 pixels taller
- **Landing**: Character squashes again, then returns to normal height

## Directional Sprites

### How Many Directions?

| Facing System | Directions | Assets Needed | Common In |
|---------------|-----------|---------------|-----------|
| Side-only | 1 (+flip) | 1 set | Platformers |
| 4-directional | 4 | 3 sets (side is mirrored) | Top-down RPGs |
| 8-directional | 8 | 5 sets (mirror 3) | Isometric, tactical |

**Mirror trick**: Draw right-facing sprites only; flip horizontally in code for left-facing. Saves 50% of directional work. Exception: asymmetric characters (shield on one arm).

### Drawing Order for Directions

Start with the **side view** — it shows the most character profile and is easiest to animate. Then:
1. Side view (primary)
2. Front view (down-facing)
3. Back view (up-facing)
4. Diagonals (if using 8-direction)

## Animation State Machine

Structure character animations as a state machine:

```
         ┌─────────┐
         │  IDLE   │◄──────────────────────┐
         └────┬────┘                        │
              │ move input                  │ no input + grounded
              ▼                             │
         ┌─────────┐                        │
         │  WALK   │────────────────────────┤
         └────┬────┘                        │
              │ speed > threshold           │
              ▼                             │
         ┌─────────┐                        │
         │   RUN   │────────────────────────┤
         └────┬────┘                        │
              │ jump pressed                │
              ▼                             │
         ┌─────────┐    landed              │
         │  JUMP   │───────────────────────►│
         └────┬────┘                        │
              │ attack pressed              │
              ▼                             │
         ┌─────────┐    anim complete       │
         │ ATTACK  │──────────────────────►─┘
         └─────────┘
```

### Transition Rules

- **Interruptible**: Idle, Walk, Run can be immediately interrupted by any action
- **Non-interruptible**: Attack plays to completion (or to a defined cancel window for combos)
- **Priority**: Hurt/Death override all other animations
- **Blending**: For smooth transitions, last frame of current anim should visually connect to first frame of next anim

## Sprite Sheet Organization

### Layout Conventions

```
Row 0: Idle (all directions)
Row 1: Walk (all directions)
Row 2: Run (all directions)
Row 3: Attack (all directions)
Row 4: Jump phases
Row 5: Hurt / Death
```

### Export Checklist

- [ ] Consistent frame size across all animations (even if sprite doesn't fill frame)
- [ ] 1–2 px padding between frames
- [ ] Transparent background (alpha channel)
- [ ] Character centered/grounded consistently in each frame
- [ ] Total sheet dimensions are power-of-2 (or engine handles packing)
- [ ] Accompanying JSON/XML metadata with frame rects and animation definitions
- [ ] Named animation tags (idle, walk, run, attack) in metadata

## Onion Skinning

Onion skinning displays previous/next frames as transparent overlays while drawing:

- **Previous frames** (typically red-tinted): Shows where you came from
- **Next frames** (typically blue/green-tinted): Shows where you're going
- Display 1–2 frames in each direction for most work
- Essential for smooth transitions between keyframes
- Available in Aseprite, Krita, Piskel, and most animation tools

## Production Tips

- **Animate before detailing**: Get the motion right with rough shapes, then refine the pixel art
- **Test at game speed early**: An animation that looks great frame-by-frame may not work at 10 FPS
- **Reuse frames**: Walk and run cycles can share some contact poses
- **Mirror trick**: Draw one direction, mirror for the other (saves ~50% work)
- **Modular characters**: Separate head/torso/legs for mix-and-match or procedural animation
- **Reference videos**: Record yourself performing the action for timing reference
- **Study games you admire**: Frame-step through animations in your favorite pixel art games
