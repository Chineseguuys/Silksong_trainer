#!/usr/bin/env python3
"""Dump .NET type/field names from an assembly, using dnfile (pure python)."""
import sys
import dnfile


def main(path: str, needle: str = "PlayerData") -> None:
    pe = dnfile.dnPE(path)
    tables = pe.net.mdtables
    print(f"# {path}")
    if tables.TypeDef is None:
        print("no TypeDef table")
        return
    for row in tables.TypeDef.rows:
        name = str(row.TypeName)
        ns = str(row.TypeNamespace)
        if needle.lower() not in name.lower() and needle.lower() not in ns.lower():
            continue
        print(f"\n## {ns + '.' if ns else ''}{name}")
        fields = row.FieldList
        # dnfile usually exposes a list of field rows here
        try:
            for f in fields:
                try:
                    print(f"  field {f.row.Name}")
                except Exception:
                    print(f"  field {f.Name}")
        except TypeError:
            print(f"  (FieldList type: {type(fields)}) {fields}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "PlayerData")
