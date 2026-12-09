#!/usr/bin/env python3
"""schema_check.py SCHEMA < DOC — exit 1 with the first path where the JSON DOC and SCHEMA differ.

The subset docs/queue-state.schema.json uses: type, enum, $ref, properties, required, additionalProperties, items.
An object schema must require each of its properties: then a key on one side only is a difference.
"""
import json
import sys

TYPES = {"object": dict, "array": list, "string": str, "boolean": bool, "null": type(None)}


def fits(v, t):
    if t == "integer":
        return isinstance(v, int) and not isinstance(v, bool)
    return isinstance(v, TYPES[t])


def check(v, s, root, path):
    if "$ref" in s:
        s = root["$defs"][s["$ref"].rsplit("/", 1)[-1]]
    if "enum" in s and v not in s["enum"]:
        return "%s: %r not in %r" % (path, v, s["enum"])
    t = s.get("type")
    if t and not any(fits(v, x) for x in ([t] if isinstance(t, str) else t)):
        return "%s: %r is no %s" % (path, v, t)
    if "properties" in s and v is not None:  # a nullable object
        if sorted(s.get("required", [])) != sorted(s["properties"]):
            return "%s: schema requires %s, lists %s" % (path, s.get("required"), list(s["properties"]))
        if s.get("additionalProperties") is not False:
            return "%s: schema allows other keys" % path
        if sorted(v) != sorted(s["properties"]):
            return "%s: keys %s, schema %s" % (path, sorted(v), sorted(s["properties"]))
        for k, sub in s["properties"].items():
            e = check(v[k], sub, root, path + "." + k)
            if e:
                return e
    if "items" in s:
        for i, x in enumerate(v):
            e = check(x, s["items"], root, "%s[%d]" % (path, i))
            if e:
                return e
    return None


schema = json.load(open(sys.argv[1]))
err = check(json.load(sys.stdin), schema, schema, "$")
if err:
    sys.exit("schema: " + err)
