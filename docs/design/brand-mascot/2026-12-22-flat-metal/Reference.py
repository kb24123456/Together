"""Export the archived V1 character with the historical offline Rive renderer."""
import json
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[4]
reference = Path(__file__).resolve().parent.parent / "2026-09-15-diligent-writing"
asset = reference / 'eye-refinement-review/deliverables/together_sphere_motion_study.riv'
output = Path(sys.argv[1]).resolve()
output.mkdir(parents=True, exist_ok=True)
for theme, color in [('light', 'FFFFFFFF'), ('dark', 'FF151517')]:
    base = json.loads((reference / f'flow-512-{theme}.json').read_text())
    events = [base['events'][0]]
    def add(frame, label, mode=0, face=0, **inputs):
        events.append(dict(frame=frame, label=label,
                           numbers={'mode':mode,'idleFace':face if not mode else -1}, **inputs))
    add(36, 'Curious', face=21)
    add(78, 'Neutral')
    add(120, 'Soft smile', face=2)
    add(162, 'Neutral')
    add(180, 'Hold pen', 1)
    add(198, 'Write', 1, booleans={'isTyping': True})
    add(306, 'Pause', 1, booleans={'isTyping': False})
    add(336, 'Resume', 1, booleans={'isTyping': True})
    add(372, 'Return', booleans={'isTyping': False})
    add(396, 'Overdue', 2)
    add(486, 'Think', 3)
    add(558, 'Return')
    add(585, 'Acknowledge', face=-1, triggers=['acknowledge'])
    add(614, 'Neutral')
    add(708, 'Celebrate', face=-1, booleans={'celebrateRequested': True})
    add(762, 'Return', booleans={'celebrateRequested': False})
    # Warm the offline runtime for five frames before the comparison starts.
    for event in events[1:]:
        event['frame'] += 5
    story = dict(base, name='OneTwo flat motion comparison', fps=30, frames=785,
                 backgroundARGB=color, video=False, pngEvery=1, pngFrames=[], events=events)
    if (output / f'rive-{theme}').exists():
        raise SystemExit('Choose a fresh output directory for the Rive comparison.')
    path = output / f'rive-{theme}.json'
    path.write_text(json.dumps(story,indent=2))
    subprocess.run([root/'work/rive-continuity-render-sequence',asset,path,output/f'rive-{theme}'],check=True)
