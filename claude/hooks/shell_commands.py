#!/usr/bin/env python3
"""Reads the text of a Bash tool call: which commands it runs, with which arguments, in which folder.

Shared by push-gate.py and pr-draft-gate.sh. It follows `cd`, simple variables, `export` and subshells.
It does not follow functions, loop variables or the output of other commands: those values are None.

As a script it prints each `gh pr <subcommand>` of a hook event as one JSON line:
    python3 -I shell_commands.py create < event.json    ->    {"dir": "/work/tree", "args": ["--draft"]}
"""

import json
import os
import re
import shlex
import sys

PREFIX_WORDS = {"if", "then", "else", "elif", "do", "while", "until", "!", "{", "time", "command", "env", "exec", "nohup"}
DECLARE_WORDS = {"export", "local", "readonly", "declare", "typeset"}
CURRENT_BRANCH = re.compile(
    r"\$\(\s*git (?:branch --show-current|rev-parse --abbrev-ref HEAD|symbolic-ref --short HEAD)\s*\)"
)
HEREDOC = re.compile(r"<<-?[ \t]*(['\"]?)(\w+)\1([^\n]*)\n(?:.*?\n)??[ \t]*\2(?=\n|\)|$)", re.S)
ASSIGNMENT = re.compile(r"^([A-Za-z_]\w*)=(.*)$", re.S)
SUBSTITUTION = re.compile(r"^(?:\w+=)?\$\((?!\()(.+?)\)?$", re.S)
VARIABLE = re.compile(r"\$(?:(\w+)|\{(\w+)(%/|:-[^${}]*)?\})")
SEPARATORS = ";&|()\n"
REDIRECTS = "<>"


def split_commands(text):
    """Split shell text into simple commands, each a list of words, with "(" and ")" in between where a
    subshell starts and ends. Raises ValueError on bad quoting."""
    text = HEREDOC.sub(r"\3", text.replace("\\\n", " "))
    text = re.sub(r"(?m)^[ \t]*#.*$", "", text)
    text = CURRENT_BRANCH.sub("HEAD", text)
    lexer = shlex.shlex(text, posix=True, punctuation_chars=SEPARATORS + REDIRECTS)
    lexer.whitespace, lexer.commenters, lexer.whitespace_split = " \t\r", "", True
    parts, words, redirected = [], [], False
    for token in lexer:
        operator = bool(token) and all(char in SEPARATORS + REDIRECTS for char in token)
        if redirected and not operator:
            redirected = False  # the file or descriptor of a redirect is not an argument
        elif operator and set(token) & set(REDIRECTS) and "(" not in token:
            redirected = True
            if words and words[-1].isdigit():
                words.pop()  # the 2 of 2>&1
        elif operator:
            redirected = False
            parts += [words, *(char for char in token if char in "()")]
            words = []
        else:
            words.append(token)
    return [part for part in [*parts, words] if part]


def expand(word, variables):
    """Expand simple variables and a leading ~. Returns None when the value is not known."""
    def value(match):
        name, modifier = match[1] or match[2], match[3] or ""
        if modifier.startswith(":-"):
            return variables.get(name) or modifier[2:]
        return variables[name].removesuffix("/") if modifier else variables[name]

    try:
        word = VARIABLE.sub(value, word)
    except KeyError:
        return None
    if "$" in word or "`" in word:
        return None
    return os.path.expanduser(word)


def commands_in(text, path, variables=None):
    """Yield (folder, name, arguments) of every command that `text` runs when it starts in `path`.
    A folder or argument that the text does not show is None. Raises ValueError on bad quoting."""
    variables = dict(os.environ) if variables is None else variables
    outer = []  # the folders to go back to when a subshell ends

    def assign(word):
        name, value = ASSIGNMENT.match(word).groups()
        value = expand(value, variables)
        variables.pop(name, None)
        if value is not None:
            variables[name] = value

    for words in split_commands(text):
        if words == "(":
            outer.append(path)
            continue
        if words == ")":
            path = outer.pop() if outer else path
            continue
        for word in words:
            quoted = SUBSTITUTION.match(word)  # "$(command)" in quotes is one word
            if quoted:
                yield from commands_in(quoted[1], path, dict(variables))
        while words and (words[0] in PREFIX_WORDS or ASSIGNMENT.match(words[0])):
            if ASSIGNMENT.match(words[0]):
                assign(words[0])
            words = words[1:]
        if not words:
            continue
        if words[0] in DECLARE_WORDS:
            for word in words[1:]:
                if ASSIGNMENT.match(word):
                    assign(word)
            continue
        name, args = words[0].rsplit("/", 1)[-1], [expand(word, variables) for word in words[1:]]
        if name == "cd":
            target = args[0] if args else os.path.expanduser("~")
            path = os.path.join(path, target) if path and target else target if target and os.path.isabs(target) else None
        yield path, name, args


def main():
    event = json.load(sys.stdin)
    text = (event.get("tool_input") or {}).get("command") or ""
    try:
        for path, name, args in commands_in(text, event.get("cwd") or os.getcwd()):
            if name == "gh" and args[:2] == ["pr", sys.argv[1]]:
                print(json.dumps({"dir": path, "args": args[2:]}))
    except ValueError as error:
        # Unreadable. Only a problem when a line or a command in it starts with the words.
        if re.search(rf"(^|[;&|(])[ \t]*gh +pr +{sys.argv[1]}\b", text, re.M):
            sys.exit(f"the command could not be parsed: {error}")


if __name__ == "__main__":
    main()
