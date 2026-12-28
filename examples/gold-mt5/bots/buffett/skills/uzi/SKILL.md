---
name: uzi
description: analyse one stock in depth with UZI-Skill (mainland China, Hong Kong, US)
---

UZI-Skill is in `~/project/UZI-Skill`. Its Python is `~/project/uzi-venv/bin/python`; use that wherever it says `python` or `python3`. It stays at one version, so do not look for updates and do not update it:

```
export UZI_NO_UPDATE_CHECK=1; cd ~/project/UZI-Skill; ~/project/uzi-venv/bin/python run.py AAPL --no-browser
```

First read its `SKILL.md` and follow it. It is only for stocks; for gold there is `skills/gold/SKILL.md`.
