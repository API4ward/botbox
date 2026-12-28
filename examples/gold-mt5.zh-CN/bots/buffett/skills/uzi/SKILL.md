---
name: uzi
description: 用 UZI-Skill 深度分析一只股票（A 股、港股、美股）
---

UZI-Skill 在 `~/project/UZI-Skill`，它的 Python 是 `~/project/uzi-venv/bin/python`，凡是写着 `python` 或 `python3` 的地方都用这一个。它固定在一个版本，所以不检查更新，也不要更新它：

```
export UZI_NO_UPDATE_CHECK=1; cd ~/project/UZI-Skill; ~/project/uzi-venv/bin/python run.py 600519.SH --no-browser
```

先读那里的 `SKILL.md`，照它做。它只分析个股；黄金用 `skills/gold/SKILL.md`。
