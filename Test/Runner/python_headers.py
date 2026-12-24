# ==================================================================================================
#  Justin Reina | python_headers.py
#  Purpose : Check Python file banners, type annotations and structured headers without importing project code.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Check Python file banners, type annotations and structured headers without importing project code."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Optional, Union
import ast
from pathlib import Path
import re
import subprocess
import sys


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[2]
SECTION_RULE = "# " + "=" * 98
DECLARATIONS = (ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        parameters
# @brief      Collect named inputs in signature order, excluding an implicit method receiver.
# @details    Keep positional-only, variadic and keyword-only inputs in their original order.
#
# @param[in]  node  Parsed declaration under review.
#
# @return     (list[ast.arg]) Documented inputs in declaration order.
####################################################################################################
def parameters(node: Union[ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef]) -> list[ast.arg]:

    if isinstance(node, ast.ClassDef):
        return []
    args = node.args
    items = [*args.posonlyargs, *args.args]
    if items and items[0].arg in ("self", "cls"):
        items.pop(0)
    if args.vararg:
        items.append(args.vararg)
    items.extend(args.kwonlyargs)
    if args.kwarg:
        items.append(args.kwarg)
    return items


####################################################################################################
# @fcn        declaration_error
# @brief      Compare each tagged section to its declaration and identify the first discrepancy.
# @details    Check border width, field grouping, argument order and the annotated result.
#
# @param[in]  node          Parsed declaration under review.
# @param[in]  source_lines  Original file lines, including any shebang.
#
# @return     (Optional[str]) First mismatch, or None when the header matches.
####################################################################################################
def declaration_error(
    node: Union[ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef],
    source_lines: list[str],
) -> Optional[str]:

    # Decorators belong to the declaration, so the block precedes the first one.
    first_line = node.decorator_list[0].lineno if node.decorator_list else node.lineno
    end = first_line - 2
    indent = " " * node.col_offset
    border = indent + "#" * (100 - node.col_offset)
    if end < 0 or source_lines[end] != border:
        return "expected a declaration header ending at column 100"
    fields = []
    for index in range(end - 1, -1, -1):
        line = source_lines[index]
        if line == border:
            break
        if line != indent + "#" and not line.startswith(indent + "# "):
            return "expected a matching declaration header border and aligned comments"
        fields.append(line[node.col_offset + 2 :])
    else:
        return "missing opening declaration header border"
    fields.reverse()
    groups = [[]]
    for line in fields:
        if not line.strip():
            groups.append([])
        elif line.startswith("@"):
            groups[-1].append(line)
        elif groups[-1] and line.startswith(" "):
            groups[-1][-1] += " " + line.strip()
        else:
            return "expected a tagged section or an indented continuation"
    if any(not group for group in groups):
        return "use one empty line between groups"
    first = groups.pop(0)
    tag = "@class" if isinstance(node, ast.ClassDef) else "@fcn"
    if (
        len(first) != 3
        or not first[0].startswith(tag.ljust(12))
        or first[0].split()[1:2] != [node.name]
    ):
        return f"expected {tag} {node.name}"
    if not first[1].startswith("@brief      ") or not first[2].startswith("@details    "):
        return f"align @brief and @details below {tag}"
    if any(len(line.split()) < 2 for line in first):
        return "empty header field"
    if groups and groups[0][0].startswith("@section    Purpose "):
        groups.pop(0)
    elif isinstance(node, ast.ClassDef):
        return "missing @section Purpose"
    args = parameters(node)
    if args:
        if any(arg.annotation is None for arg in args):
            return "missing parameter annotation"
        section = groups.pop(0) if groups else []
        if len(section) != len(args):
            return "parameter count differs from signature"
        columns = set()
        for arg, line in zip(args, section):
            match = re.fullmatch(r"@param\[in(?:,out)?\] +(\w+) +(\S.*)", line)
            if (
                not match
                or match[1] != arg.arg
                or (line.startswith("@param[in]") and match.start(1) != 12)
            ):
                return "expected @param for " + arg.arg
            columns.add(match.start(2))
        if len(columns) != 1:
            return "align parameter descriptions"
    if isinstance(node, ast.ClassDef):
        result = node.name
    elif node.returns is None:
        return "missing return annotation"
    else:
        result = ast.unparse(node.returns)
    if (
        not groups
        or len(groups[0]) != 1
        or not groups.pop(0)[0].startswith("@return     (" + result + ")")
    ):
        return "expected @return (" + result + ")"
    for group in groups:
        if any(
            not line.startswith(("@pre ", "@post ", "@note ", "@section ", "@raises "))
            for line in group
        ):
            return "unexpected trailing field"
    return None


####################################################################################################
# @fcn        check_file
# @brief      Check a single source string and return its declaration count and diagnostics.
# @details    Parse without executing the module and report line numbers for nested declarations.
#
# @param[in]  path    File or directory being checked.
# @param[in]  source  Complete source text to inspect.
#
# @return     (tuple[int, list[str]]) Declaration count and source diagnostics.
####################################################################################################
def check_file(path: Path, source: str) -> tuple[int, list[str]]:

    tree = ast.parse(source, filename=str(path))
    errors = []
    source_lines = source.splitlines()
    lines = source_lines
    for number, line in enumerate(lines, start=1):
        if re.fullmatch(r"# *=+", line) and line != SECTION_RULE:
            errors.append(f"{path}:{number}: expected a 100-column section divider")
    if lines and lines[0].startswith("#!"):
        lines = lines[1:]
    if (
        len(lines) < 8
        or lines[0] != SECTION_RULE
        or lines[7] != lines[0]
        or not lines[1].endswith(" | " + path.name)
        or any(
            not line.startswith("#  " + field + " ") or not line.split(":", 1)[-1].strip()
            for line, field in zip(
                lines[2:7], ("Purpose :", "License :", "Author  :", "Created :", "Last Rev:")
            )
        )
        or not ast.get_docstring(tree)
        or "# Imports & Globals" not in lines
    ):
        errors.append(f"{path}:1: missing or stale Python file header")
    count = 0
    for node in ast.walk(tree):
        if isinstance(node, DECLARATIONS):
            count += 1
            issue = declaration_error(node, source_lines)
            end = node.end_lineno
            following = end
            while following < len(source_lines) and not source_lines[following].strip():
                following += 1
            if (
                not issue
                and following < len(source_lines)
                and not re.match(r"\s*(?:elif|else|except|finally)\b", source_lines[following])
                and source_lines[end:following] != ["", ""]
            ):
                issue = "expected two blank lines after the definition"
            if issue:
                errors.append(f"{path}:{node.lineno}: {node.name}: {issue}")
    return count, errors


# ==================================================================================================
# CLI
# ==================================================================================================


####################################################################################################
# @fcn        main
# @brief      Report header violations across tracked and new Python files visible to Git.
# @details    Check Python file banners, type annotations and structured headers without
#             importing project code.
#
# @return     (int) Process exit status.
####################################################################################################
def main() -> int:

    output = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.py"],
        cwd=ROOT,
    )
    files = sorted({Path(p) for p in output.decode().split("\0") if p and (ROOT / p).is_file()})
    if not files:
        raise RuntimeError("Empty Python inventory")
    total = 0
    errors = []
    for path in files:
        count, issues = check_file(path, (ROOT / path).read_text(encoding="utf-8"))
        total += count
        errors.extend(issues)
    for error in errors:
        print(error, file=sys.stderr)
    print(f"Python headers: {len(files)} files, {total} declarations, {len(errors)} issues")
    return int(bool(errors))


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    sys.exit(main())
