
def risk_score(current, capacity, inflow_per_min, outflow_per_min):
    load = current / max(capacity, 1)
    growth = max(inflow_per_min - outflow_per_min, 0)
    score = min(100, int(70*load + 30*min(growth/100, 1)))
    return score
