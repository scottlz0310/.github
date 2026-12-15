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

// FROM と COPY --from が参照する外部イメージ。ステージ名の参照は含まない。
function imageReferences(dockerfile) {
  const lines = dockerfile
    .split("\n")
    .filter((line) => !line.trimStart().startsWith("#"))
    .join("\n")
    .replace(/\\\r?\n/g, " ")
    .split("\n");
  const stages = new Set();
  const references = [];
  for (const line of lines) {
    const from = line.match(/^\s*FROM\s+(?:--\S+\s+)*(\S+)(?:\s+AS\s+(\S+))?/i);
    const copy = line.match(/^\s*(?:COPY|ADD)\s.*?--from=(\S+)/i);
    const reference = from?.[1] ?? copy?.[1];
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
