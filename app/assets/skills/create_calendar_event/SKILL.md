---
name: create_calendar_event
description: Remind the user about something, or put an event in their calendar, at a given date and time.
---

# create_calendar_event

## Instructions

Use this skill whenever the user wants to be **reminded** about something, or
asks to schedule, book, block out, or add anything to their calendar. "Remind
me about X", "add X to my calendar", "don't let me miss X" and "schedule X" all
mean this skill. A reminder and a calendar event are the same thing here.

Call the `run_intent` tool with these exact parameters:

- intent: `create_calendar_event`
  This value is fixed. Copy it exactly, with underscores. It is **not** the
  name of this skill file and it is never spelled with hyphens.
- parameters: a JSON string with these fields:
  - title: the title of the event. String.
  - day_offset: how many days from today. Integer. 0 = today, 1 = tomorrow.
  - hour: the start hour in 24-hour time (0–23). Integer.
  - minute: the start minute (0–59). Integer. Defaults to 0.
  - duration_minutes: how long the event lasts. Integer. Defaults to 60.

Do NOT ask the user for a calendar date and do NOT compute dates yourself.
Map the words straight onto `day_offset` and `hour`:

- "today" → day_offset: 0
- "tomorrow" → day_offset: 1
- "in N days" → day_offset: N
- "3pm" → hour: 15   "noon" → hour: 12   "9am" → hour: 9   "6pm" → hour: 18

If a previous tool already returned `day_offset`, `hour`, `minute` or
`duration_minutes`, reuse those values verbatim. They are already correct — do
not recalculate them.

Call the tool immediately; do not ask follow-up questions.

Examples:
- "Team meeting tomorrow at 3pm" →
  `{ "title": "Team Meeting", "day_offset": 1, "hour": 15 }`
- "Lunch tomorrow at noon for 90 minutes" →
  `{ "title": "Lunch", "day_offset": 1, "hour": 12, "duration_minutes": 90 }`
- "Gym today at 6pm" →
  `{ "title": "Gym", "day_offset": 0, "hour": 18 }`
