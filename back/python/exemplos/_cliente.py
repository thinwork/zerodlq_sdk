"""Cliente usado pelos exemplos. Defina antes de rodar:

ZERODLQ_URL=https://zerodlq.exemplo.invalid
ZERODLQ_CHAVE=zdlq_xxxxxxxx...
"""

import os
from datetime import datetime, timedelta, timezone

from zerodlq import ZeroDLQ

zerodlq = ZeroDLQ(url=os.environ.get("ZERODLQ_URL", ""), chave=os.environ.get("ZERODLQ_CHAVE", ""))


def periodo(dias: int) -> dict:
    """Últimos `dias` no formato aceito pela consulta."""
    ate = datetime.now(timezone.utc)
    return {"de": (ate - timedelta(days=dias)).isoformat(), "ate": ate.isoformat()}
