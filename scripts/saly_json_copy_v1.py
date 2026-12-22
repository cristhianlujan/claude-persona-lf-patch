"""Deep copy for the JSON packets of the SALY chain.

Every stage is re-validated from the start, so the same packets are copied thousands of times and
the generic copy was half of the run time. Plain dicts and lists are copied here; anything else
keeps the standard behaviour. Two references to one block become two copies.
"""
from copy import deepcopy as _standard

_PLAIN = (str, int, float, bool, type(None))


def deepcopy(value):
    kind = type(value)
    if kind in _PLAIN:
        return value
    if kind is dict:
        return {k: v if type(v) in _PLAIN else deepcopy(v) for k, v in value.items()}
    if kind is list:
        return [v if type(v) in _PLAIN else deepcopy(v) for v in value]
    return _standard(value)
