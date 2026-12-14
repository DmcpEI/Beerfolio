"""Train the offline ranker on invented names only. Requires Python 3 and NumPy."""
import json
from pathlib import Path
import random

import numpy as np


def features(query, candidate, brewer, brand):
    # Keep in sync with MatchModel.features. Inputs are normalized strings.
    a, b = set(query.split()), set(candidate.split())
    x, y = set(brewer.split()), set(brand.split())
    q, c = query.replace(" ", ""), candidate.replace(" ", "")

    def triples(s):
        return {s[i:i+3] for i in range(len(s) - 2)}

    u, v = triples(q), triples(c)
    return [len(a & b) / len(a), len(a & b) / len(b),
            2 * len(u & v) / max(1, len(u) + len(v)), q == c,
            len(x & y) / max(1, len(x)), bool(x),
            len((a - b) & y) / max(1, len(a - b)),
            min(len(q), len(c)) / max(len(q), len(c))]


def examples():
    rng = random.Random(127)
    styles = ["ipa", "pale ale", "pils", "lager", "witbier", "porter", "stout"]
    variants = ["hazy", "red", "dry", "double", "zero", "0 0", "reserve"]

    def word():
        return "".join(rng.choices("abcdefghijklmnopqrstuvwxyz", k=rng.randint(4, 10)))

    for _ in range(6000):
        brand = word()
        name = rng.choice([word(), word() + " " + word(), brand]) + " " + rng.choice(styles)
        brewer = rng.choice(["", "", brand, brand + " brewing"])
        maker = brand + " brewing company"
        pos = rng.randrange(3, len(name))
        noisy = name[:pos] + rng.choice("abcdefghijklmnopqrstuvwxyz") + name[pos + 1:]
        query = rng.choice([name, name, name.replace(" ", ""), noisy, brand + " " + name])
        yield features(query, name, brewer, maker), 1
        other = rng.choice([name + " " + rng.choice(variants), name.split()[0],
                            rng.choice(variants) + " " + name, word() + " " + name,
                            name.split()[0] + " " + word()])
        yield features(query, other, brewer, maker), 0
        yield features(query, name, brand, word() + " brewing company"), 0


def quantize(weights):
    scale = float(np.max(np.abs(weights))) / 127
    return dict(scale=scale, weights=np.rint(weights / scale).astype(int).tolist())


def train():
    rng = np.random.default_rng(42)
    inputs, targets = zip(*examples())
    x, y = np.array(inputs, dtype=float), np.array(targets, dtype=float)
    # Biases are folded into the last input of each layer.
    x = np.column_stack((x, np.ones(len(x))))
    hidden = rng.normal(0, .35, (9, 8))
    output = rng.normal(0, .35, 9)
    for _ in range(80):
        for batch in np.array_split(rng.permutation(len(x)), 120):
            a = x[batch]
            z = np.tanh(a @ hidden)
            error = (1 / (1 + np.exp(-(z @ output[:-1] + output[-1]))) - y[batch]) / len(a)
            hidden -= .15 * a.T @ ((error[:, None] * output[:-1]) * (1 - z*z))
            output[:-1] -= .15 * z.T @ error
            output[-1] -= .15 * error.sum()
    model = dict(hidden=quantize(hidden.T), output=quantize(output))
    path = Path(__file__).resolve().parents[1] / "Beerfolio/BeerIndex/Matcher.json"
    path.write_text(json.dumps(model, indent=2) + "\n")
    print(f"{len(x)} synthetic pairs, {path.stat().st_size} bytes")


if __name__ == "__main__":
    train()
