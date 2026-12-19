/**
 * A small Lua 5.1 tokenizer: just enough to find code tokens while skipping strings and
 * comments. Used by the syntax gate (to catch Lua 5.2+ syntax LuaJIT accepts) and by the
 * forbidden-API scan. It is not a parser and does not validate the file.
 */
export type Token = {
  kind: "name" | "number" | "string" | "symbol";
  text: string;
  line: number;
};

export type Comment = { text: string; line: number };

export type Lexed = { tokens: Token[]; comments: Comment[] };

/** Length of a long bracket opener at `i` ("[[" = 0, "[==[" = 2), or -1 if none. */
function longBracketLevel(source: string, i: number): number {
  if (source[i] !== "[") return -1;
  let j = i + 1;
  while (source[j] === "=") j++;
  return source[j] === "[" ? j - i - 1 : -1;
}

function countLines(text: string): number {
  let n = 0;
  for (const ch of text) if (ch === "\n") n++;
  return n;
}

export function lex(source: string): Lexed {
  const tokens: Token[] = [];
  const comments: Comment[] = [];
  let i = 0;
  let line = 1;
  const n = source.length;

  while (i < n) {
    const ch = source[i] as string;

    if (ch === "\n") {
      line++;
      i++;
      continue;
    }
    if (ch === " " || ch === "\t" || ch === "\r") {
      i++;
      continue;
    }

    // Comments: --[[ long ]] or -- to end of line
    if (ch === "-" && source[i + 1] === "-") {
      const level = longBracketLevel(source, i + 2);
      if (level >= 0) {
        const close = `]${"=".repeat(level)}]`;
        const end = source.indexOf(close, i + 4 + level);
        const stop = end === -1 ? n : end + close.length;
        const text = source.slice(i, stop);
        comments.push({ text, line });
        line += countLines(text);
        i = stop;
      } else {
        const end = source.indexOf("\n", i);
        const stop = end === -1 ? n : end;
        comments.push({ text: source.slice(i, stop), line });
        i = stop;
      }
      continue;
    }

    // Long strings
    const level = longBracketLevel(source, i);
    if (level >= 0) {
      const close = `]${"=".repeat(level)}]`;
      const end = source.indexOf(close, i + 2 + level);
      const stop = end === -1 ? n : end + close.length;
      const text = source.slice(i, stop);
      tokens.push({ kind: "string", text, line });
      line += countLines(text);
      i = stop;
      continue;
    }

    // Short strings
    if (ch === '"' || ch === "'") {
      let j = i + 1;
      while (j < n && source[j] !== ch && source[j] !== "\n") {
        if (source[j] === "\\") j++;
        j++;
      }
      const text = source.slice(i, j + 1);
      tokens.push({ kind: "string", text, line });
      line += countLines(text);
      i = j + 1;
      continue;
    }

    // Names and keywords
    if (/[A-Za-z_]/.test(ch)) {
      let j = i + 1;
      while (j < n && /[A-Za-z0-9_]/.test(source[j] as string)) j++;
      tokens.push({ kind: "name", text: source.slice(i, j), line });
      i = j;
      continue;
    }

    // Numbers, including suffixes Lua 5.1 does not allow (kept so callers can flag them)
    if (/[0-9]/.test(ch) || (ch === "." && /[0-9]/.test(source[i + 1] ?? ""))) {
      let j = i + 1;
      while (j < n && /[0-9A-Za-z_.]/.test(source[j] as string)) {
        if (/[eEpP]/.test(source[j] as string) && /[+-]/.test(source[j + 1] ?? "")) j++;
        j++;
      }
      tokens.push({ kind: "number", text: source.slice(i, j), line });
      i = j;
      continue;
    }

    // Symbols: longest first
    const three = source.slice(i, i + 3);
    const two = source.slice(i, i + 2);
    if (three === "...") {
      tokens.push({ kind: "symbol", text: three, line });
      i += 3;
    } else if (["==", "~=", "<=", ">=", "..", "::", "//", "<<", ">>"].includes(two)) {
      tokens.push({ kind: "symbol", text: two, line });
      i += 2;
    } else {
      tokens.push({ kind: "symbol", text: ch, line });
      i++;
    }
  }
  return { tokens, comments };
}

export type SyntaxIssue = { line: number; message: string };

/**
 * Lua 5.2+ syntax that LuaJIT (and luacheck) accept but WoW's Lua 5.1 rejects. A real Lua 5.1
 * parser (luac5.1 -p) catches these too; this scan covers machines without one.
 */
export function newerSyntax(source: string): SyntaxIssue[] {
  const issues: SyntaxIssue[] = [];
  for (const token of lex(source).tokens) {
    if (token.kind === "name" && token.text === "goto") {
      issues.push({ line: token.line, message: "`goto` is Lua 5.2+; WoW runs Lua 5.1" });
    } else if (token.kind === "symbol" && token.text === "::") {
      issues.push({ line: token.line, message: "`::label::` is Lua 5.2+; WoW runs Lua 5.1" });
    } else if (token.kind === "symbol" && ["//", "<<", ">>", "&", "|"].includes(token.text)) {
      issues.push({
        line: token.line,
        message: `\`${token.text}\` is a Lua 5.3 operator; use math.floor or the bit library`,
      });
    } else if (token.kind === "number" && /(?:u?ll|i)$/i.test(token.text)) {
      issues.push({
        line: token.line,
        message: `\`${token.text}\` uses a LuaJIT number suffix WoW rejects`,
      });
    }
  }
  const seen = new Set<string>();
  return issues.filter((issue) => {
    const key = `${issue.line}:${issue.message}`;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}
