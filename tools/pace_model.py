"""Rough pacing model (Dec 29). Run: python3 tools/pace_model.py [overrides.json]
BASE mirrors src/shared/Config.luau; keep them in step when tuning.
 for one Eat 1 Million Pongal run (solo or N players sharing the pile).
Greedy player: eats with the best tool, sells when full, buys the cheapest affordable upgrade
in a priority order after each sale. Crude, only for comparing tunings."""
import math, sys, json

CELLS = 71428
PER = 14
GOAL = 1_000_000
SURF = 0.5        # share of a tool's shape that hits pongal at the pile surface
ANDA_FILL = 0.8
SPEED = 17        # studs/s average (walk 16 / sprint 26)
PROMPT = 1.0      # seconds at the clinic
AIM = 0.6         # share of swings that hit (aim, moving between spots)

def load(cfg):
    return cfg

BASE = {
    "Vayiru": [300, 480, 720, 1050, 1450, 1950, 2600, 3400, 4300, 5300, 6500],
    "Vayiru_c": [100, 300, 700, 1400, 2600, 4400, 7000, 10500, 15000, 21000],
    "Cash": [1, 1.25, 1.5, 1.75, 2, 2.5], "Cash_c": [500, 4000, 15000, 40000, 90000],
    "SpoonU_c": [600], "SpoonSize": [1.6, 2.0, 2.4, 2.8, 3.2], "SpoonSize_c": [250, 400, 600, 900],
    "SpoonSpd": [0.35, 0.30, 0.26, 0.22, 0.18], "SpoonSpd_c": [300, 450, 700, 1000],
    "KadaiU_c": [3500], "KReach": [5, 6, 7, 8, 9], "KReach_c": [2200, 3500, 5500, 8500],
    "KWidth": [30, 35, 40, 45, 50], "KWidth_c": [2700, 4000, 6000, 9000],
    "KSpd": [0.40, 0.35, 0.30, 0.26, 0.22], "KSpd_c": [3000, 4500, 7000, 11000],
    "AndaU_c": [35000], "ARad": [2, 2.5, 3, 3.5, 4], "ARad_c": [36000, 45000, 55000, 65000],
    "ADepth": [6, 8, 10, 12, 14], "ADepth_c": [36000, 46000, 58000, 70000],
    "ASpd": [0.60, 0.50, 0.42, 0.36, 0.30], "ASpd_c": [40000, 52000, 64000, 78000],
}

def sim(T, players=1, verbose=False):
    lv = {k: 0 for k in ["Vayiru", "Cash", "SpoonU", "SpoonSize", "SpoonSpd", "KadaiU", "KReach", "KWidth", "KSpd", "AndaU", "ARad", "ADepth", "ASpd"]}
    rupees = 0
    t = 0.0
    eaten_total = 0  # whole server, cells
    def maxed(k):
        return lv[k] >= len(T[k + "_c"])
    def tool_rate():
        best = ("Hand", 1 / 0.18)
        if lv["SpoonU"]:
            r = T["SpoonSize"][lv["SpoonSize"]]
            cells = max(1, 4 / 3 * math.pi * r ** 3 * SURF)
            best = max(best, ("Spoon", min(cells, 400) / T["SpoonSpd"][lv["SpoonSpd"]]), key=lambda x: x[1])
        if lv["KadaiU"]:
            L = T["KReach"][lv["KReach"]]; th = math.radians(T["KWidth"][lv["KWidth"]])
            cells = 1 / 3 * math.pi * (L * math.tan(th)) ** 2 * L * SURF
            best = max(best, ("Kadai", min(cells, 400) / T["KSpd"][lv["KSpd"]]), key=lambda x: x[1])
        if lv["AndaU"]:
            r = T["ARad"][lv["ARad"]]; d = T["ADepth"][lv["ADepth"]]
            cells = math.pi * r * r * d * ANDA_FILL
            best = max(best, ("Anda", min(cells, 400) / T["ASpd"][lv["ASpd"]]), key=lambda x: x[1])
        return best
    order = ["Vayiru", "SpoonU", "SpoonSize", "SpoonSpd", "Cash", "KadaiU", "KReach", "KWidth", "KSpd",
             "AndaU", "ARad", "ADepth", "ASpd"]
    marks = {}
    while eaten_total < CELLS * 0.985:
        cap_cells = T["Vayiru"][lv["Vayiru"]] / PER
        name, rate = tool_rate()
        rate *= AIM
        # depth of the pile face: grows as the pile is eaten (3 storeys done one after another)
        frac_storey = (eaten_total % (CELLS / 3)) / (CELLS / 3)
        dist = 38 + 10 + frac_storey * 80  # clinic -> pile face, studs
        trip = 2 * dist / SPEED + PROMPT
        # a fill cycle; other players eat at the same pace meanwhile
        eat_time = cap_cells / rate
        cyc = eat_time + trip
        t += cyc
        eaten_total += cap_cells * players
        rupees += cap_cells * PER * T["Cash"][lv["Cash"]]
        # spend
        bought = True
        while bought:
            bought = False
            for k in order:
                if k == "KadaiU" and not (maxed("SpoonSize") and maxed("SpoonSpd")): continue
                if k == "AndaU" and not (maxed("KReach") and maxed("KWidth") and maxed("KSpd")): continue
                if k in ("SpoonSize", "SpoonSpd") and not lv["SpoonU"]: continue
                if k in ("KReach", "KWidth", "KSpd") and not lv["KadaiU"]: continue
                if k in ("ARad", "ADepth", "ASpd") and not lv["AndaU"]: continue
                if maxed(k): continue
                c = T[k + "_c"][lv[k]]
                if c <= rupees:
                    rupees -= c; lv[k] += 1; bought = True
                    if k.endswith("U") and k not in marks:
                        marks[k] = t
                    break
        for f in (1, 2):
            key = "floor%d" % (f + 1)
            if key not in marks and eaten_total >= CELLS / 3 * f:
                marks[key] = t
    marks["end"] = t
    return {k: round(v / 60, 1) for k, v in marks.items()}, lv

if __name__ == "__main__":
    T = dict(BASE)
    if len(sys.argv) > 1:
        T.update(json.load(open(sys.argv[1])))
    for n in (1, 2, 4, 8):
        m, lv = sim(T, n)
        print(n, "players:", m)
