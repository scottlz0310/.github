// mise.toml の版と、Dockerfile が使うイメージの版が一致するかを検査する。
// 引数は Dockerfile の path。版はカレントディレクトリの mise.toml / .mise.toml から読む。
// 違反は終了コード 1。
import { existsSync, readFileSync } from "node:fs";

// Docker Hub の公式イメージ名と、mise のツール名（別名を含む）
const TOOLS_BY_IMAGE = {
  node: ["node", "nodejs"],
  "oven/bun": ["bun"],
  golang: ["go", "golang"],
  python: ["python"],
  rust: ["rust"],
};

function declaredVersions() {
  const declared = new Map();
  for (const path of ["mise.toml", ".mise.toml"]) {
    if (!existsSync(path)) continue;
    const { tools = {} } = Bun.TOML.parse(readFileSync(path, "utf8"));
    for (const [tool, value] of Object.entries(tools)) {
      const versions = [value]
        .flat()
        .map((entry) => (typeof entry === "string" ? entry : entry.version));
      declared.set(tool, { path, versions });
    }
  }
  return declared;
}

// 引用符で囲んだ部分を含む、空白区切りの語
const WORD = /(?:"(?:\\.|[^"\\])*"|'[^']*'|\\.|[^\s"'\\])+/g;

// 引用符とエスケープを、BuildKit のシェル解釈と同じに取り除く
function unquote(word) {
  return word.replace(
    /'([^']*)'|"((?:\\.|[^"\\])*)"|\\(.)/g,
    (_, single, double, escaped) =>
      single ?? double?.replace(/\\(["$\\])/g, "$1") ?? escaped,
  );
}

// ヒアドキュメントの本文は命令ではない。最後の終端の行の位置を返す。
function skipHeredocs(lines, index, instruction) {
  if (!/^(?:RUN|COPY|ADD)\s/i.test(instruction)) return index;
  // 引用符が閉じていない行では、BuildKit もヒアドキュメントを取り出さない
  if (instruction.replace(WORD, "").trim() !== "") return index;
  let end = index;
  for (const word of instruction.match(WORD) ?? []) {
    const heredoc = word.match(/^\d*<<(-?)([^<]+)$/);
    if (!heredoc) continue;
    const [, stripTabs, quoted] = heredoc;
    const name = unquote(quoted);
    do {
      end += 1;
      if (end >= lines.length) {
        throw new Error(`ヒアドキュメント ${name} の終端がありません。`);
      }
    } while (
      (stripTabs ? lines[end].replace(/^\t+/, "") : lines[end]) !== name
    );
  }
  return end;
}

// Dockerfile を論理命令に分ける。escape 指令、継続行、ヒアドキュメントは BuildKit と同じに扱う。
function instructions(dockerfile) {
  const lines = dockerfile.replace(/^\uFEFF/, "").split(/\r?\n/);
  let escapeChar = "\\";
  // パーサー指令は、ファイル先頭に続く `# key=value` の行だけ
  for (const line of lines) {
    const directive = line
      .trimStart()
      .match(/^#\s*(syntax|escape|check)\s*=\s*(.*?)\s*$/i);
    if (!directive) break;
    if (directive[1].toLowerCase() === "escape") escapeChar = directive[2];
  }
  // エスケープ文字を 2 つ重ねた行末は、継続ではない
  const continuation =
    escapeChar === "`" ? /(?<!`)`[ \t]*$/ : /(?<!\\)\\[ \t]*$/;

  const result = [];
  let instruction = "";
  const finish = (index) => {
    const body = instruction.replace(/^ONBUILD\s+/i, "");
    instruction = "";
    result.push(body);
    return skipHeredocs(lines, index, body);
  };
  for (let index = 0; index < lines.length; index += 1) {
    const trimmed = lines[index].trimStart();
    // コメント行と空行は、継続中の命令にも含まれない
    if (trimmed === "" || trimmed.startsWith("#")) continue;
    // 先頭の行だけ字下げを除く。継続行の空白は語の区切りになる。
    const line = instruction === "" ? trimmed : lines[index];
    instruction += line.replace(continuation, "");
    if (!continuation.test(line)) index = finish(index);
  }
  if (instruction !== "") finish(lines.length);
  return result;
}

// FROM と COPY --from が参照する外部イメージ。ステージ名の参照は含まない。
function imageReferences(dockerfile) {
  const stages = new Set();
  const references = [];
  for (const instruction of instructions(dockerfile)) {
    const from = instruction.match(
      /^FROM\s+(?:--\S+\s+)*(\S+)(?:\s+AS\s+(\S+))?/i,
    );
    const copy = instruction.match(/^(?:COPY|ADD)\s.*?--from=(\S+)/i);
    const written = from?.[1] ?? copy?.[1];
    const reference = written && unquote(written);
    if (reference && !stages.has(reference.toLowerCase())) {
      references.push(reference);
    }
    if (from?.[2]) stages.add(from[2].toLowerCase());
  }
  return references;
}

function parseReference(reference) {
  const [withoutDigest] = reference.split("@");
  const colon = withoutDigest.indexOf(":", withoutDigest.lastIndexOf("/") + 1);
  const name = colon < 0 ? withoutDigest : withoutDigest.slice(0, colon);
  return {
    name: name.replace(/^docker\.io\//, "").replace(/^library\//, ""),
    tag: colon < 0 ? "" : withoutDigest.slice(colon + 1),
  };
}

// イメージの版は、mise の版と同じか、より細かい指定でなければならない。
function matches(tag, versions) {
  const version = tag.match(/^\d+(?:\.\d+)*(?=$|-)/)?.[0];
  return versions.some(
    (declared) =>
      version === declared || version?.startsWith(`${declared}.`) === true,
  );
}

const declared = declaredVersions();
for (const path of process.argv.slice(2)) {
  for (const reference of imageReferences(readFileSync(path, "utf8"))) {
    const { name, tag } = parseReference(reference);
    const tool = TOOLS_BY_IMAGE[name]?.find((key) => declared.has(key));
    if (!tool) continue;
    const { path: config, versions } = declared.get(tool);
    if (!matches(tag, versions)) {
      console.error(
        `${path}: ${reference} の版が ${config} の ${tool} = ${versions.join(", ")} と一致しません。`,
      );
      process.exitCode = 1;
    }
  }
}
