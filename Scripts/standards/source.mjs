// Shared helpers for reading source code without a parser.
const TOKENS = /"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\/\/[^\n]*|\/\*[\s\S]*?\*\//g;

export const lineAt = (text, index) => text.slice(0, index).split("\n").length;

const blank = (text) => text.replace(/[^\n]/g, " ");

// Replaces comments and strings with spaces, so that their contents are not mistaken for code.
export const codeOnly = (source) => source.replace(TOKENS, blank);

export function commentsIn(source) {
  const comments = [];
  for (const match of source.matchAll(TOKENS)) {
    if (!match[0].startsWith("/")) continue;
    const lineStart = source.lastIndexOf("\n", match.index) + 1;
    comments.push({
      text: match[0],
      line: lineAt(source, match.index),
      followsCode: source.slice(lineStart, match.index).trim() !== "",
    });
  }
  return comments;
}

function matching(code, start, open, close) {
  let depth = 0;
  for (let index = start; index < code.length; index += 1) {
    if (code[index] === open) depth += 1;
    if (code[index] === close && --depth === 0) return index;
  }
  return code.length;
}

function block(code, declaration, start) {
  const end = matching(code, start, "{", "}");
  return {
    body: code.slice(start + 1, end),
    line: lineAt(code, declaration),
    lines: lineAt(code, end) - lineAt(code, start) + 1,
  };
}

export function swiftFunctions(code) {
  const found = [];
  for (const match of code.matchAll(/\b(func\s+[^\s(<]+|init[?]?)\s*(?:<[^>{]*>)?\s*\(/g)) {
    const open = match.index + match[0].length - 1;
    const close = matching(code, open, "(", ")");
    const tail = /^[^{}\n;]*(?:\n\s*where[^{]*)?\{/.exec(code.slice(close + 1));
    if (!tail || /[.\w]$/.test(code.slice(0, match.index))) continue;
    found.push({
      name: match[1].replace(/^func\s+/, ""),
      parameters: (code.slice(open, close).match(/\w+\s*:/g) ?? []).length,
      ...block(code, match.index, close + tail[0].length),
    });
  }
  return found;
}

export function swiftTypes(code) {
  const pattern = /\b(struct|class|enum|protocol|extension|actor)\s+([A-Za-z_][\w.]*)[^{};]*\{/g;
  return [...code.matchAll(pattern)]
    .filter((match) => !["func", "var", "let"].includes(match[2]))
    .map((match) => {
      const isPublic = /\bpublic\s+(?:final\s+|indirect\s+)*$/.test(code.slice(0, match.index));
      return { kind: match[1], name: match[2], isPublic, ...block(code, match.index, match.index + match[0].length - 1) };
    });
}

// Finds the end by indentation, because braces in regular expressions and templates cannot be told apart here.
export function javaScriptFunctions(source) {
  const lines = source.split("\n");
  const start = /^( *)(?:export )?(?:async )?(?:function\s+(\w+)|(?!(?:if|for|while|switch|catch)\b)(#?\w+))\s*\(.*\)\s*\{$/;
  return lines.flatMap((text, index) => {
    const match = start.exec(text);
    if (!match) return [];
    const end = lines.findIndex((line, position) => position > index && line.startsWith(`${match[1]}}`));
    return [{ name: match[2] ?? match[3], line: index + 1, lines: (end < 0 ? lines.length : end) - index + 1 }];
  });
}

export function maximumDepth(body) {
  let depth = 0;
  let maximum = 0;
  for (const character of body) {
    if (character === "{") maximum = Math.max(maximum, ++depth);
    if (character === "}") depth -= 1;
  }
  return maximum;
}
