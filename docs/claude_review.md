# Naturalness review by Claude

Claude reviews every run PR titled "Run <id>: review" instead of Brandon. A scheduled task in the Claude desktop
app runs this procedure; Brandon only merges (or closes) when Claude's verdict says so.

## Procedure
1. `scripts/review/contact_sheets.sh <run_id> <scratch_dir>`: one PNG per clip, 12 evenly spaced frames,
   each frame side-by-side (left: approved model, right: new model).
2. Look at every sheet. Map the GIF prefix (the eval id, e.g. `hacia_atras`) to the checklist id with the `eval`
   field of `configs/skills_checklist.yaml`; skills without a clip stay out of the block.
3. Score the **right** figure against how a real footballer moves, and compare it with the left one.
4. Post ONE PR comment with the block below (`gh pr comment`). The apply-review workflow stores it within ~1 min.

```yaml
naturalness:
  <checklist_id>: {score: 1-5, vs_previous: better|same|worse, defects: [..]}
comments: |
  🤖 Review by Claude. Verdict: MERGE | CLOSE. One line per notable finding.
```

## Rubric (real football movement)
- **5** indistinguishable from a player · **4** natural, minor details · **3** visibly artificial ·
  **2** robotic or odd · **1** fails or unnatural. ≥ 4 counts as natural.
- Look for: upright but slightly forward trunk when running; knees bend on landing and on the support leg;
  arms swing opposite to the legs; feet plant without sliding; balance kept at the end of the clip;
  the kick has a backswing, a planted support foot and a follow-through; get-ups end standing.
- Defects: `sliding`, `stiff`, `jerky`, `falls`, `unstable_end`, `odd_posture`, `odd_arms`, `fails`, `other`.
- Frames after the mocap ends show the figure standing still: that is padding, not a defect.

## Verdict
- **MERGE** when the new model gains more skills than it loses, nothing basic (standing, walking, getting up)
  falls or fails, and no skill drops by 2 or more points.
- **CLOSE** otherwise, naming the skill that blocks it.
- Limits: still frames at ~130 px per figure; fine details (foot sliding, jerk) come from the metrics in the report.
