#!/usr/bin/env node
// Managed Harness file: do not edit in the project.
// Checks the frontend structure and styles that tsc and ESLint do not check.
// Only reads <app>/src files and builds nothing, so it can run at any time. No dependencies.
//
//   node tools/check-web-structure.mjs                 — all checks with the list of violations
//   node tools/check-web-structure.mjs --summary       — counts only
//   node tools/check-web-structure.mjs --app=<folder>  — another frontend in the repository (default: web)
//
// Rules (docs/engineering/code-style-react.md):
//   W4  — no catch-all folders utils / helpers / types / constants / services / common;
//   W4  — only TypeScript in src: no .js / .jsx files;
//   W30 — no colour literals outside src/styles/: #hex, rgb() / hsl() / hwb() / lab() / lch() / oklab() /
//         oklch() / color(), colour names (in CSS in values, in TS a string that is entirely a colour name);
//   W30 — in .module.css sizes only through token variables: px / rem / em literals are only 0 and 1px;
//   W30 — global (non-module) .css only in src/styles/;
//   W30 — no styled() calls;
//   W30 — every <Name>.module.css has <Name>.tsx next to it.
//
// Comments are not checked: they are cut out of the text (keeping line numbers) instead of skipping lines by their
// first character, which would miss selectors such as `* {` and code after `/* … */` on the same line.
//
// Exit code: 0 — no violations, 1 — violations found, 2 — no <app>/src folder or unknown argument.

import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const repoRoot = path.resolve(
    path.dirname(fileURLToPath(import.meta.url)),
    "..",
);
const APP_OPTION = "--app=";
const cliArguments = process.argv.slice(2);
const unknownArgument = cliArguments.find(
    (argument) => argument !== "--summary" && !argument.startsWith(APP_OPTION),
);
if (unknownArgument !== undefined) {
    console.error(`Unknown argument: ${unknownArgument}`);
    process.exit(2);
}
const appFolder =
    cliArguments
        .find((argument) => argument.startsWith(APP_OPTION))
        ?.slice(APP_OPTION.length) || "web";
const srcDir = path.join(repoRoot, appFolder, "src");
const stylesDir = path.join(srcDir, "styles");
const summaryOnly = cliArguments.includes("--summary");

const FORBIDDEN_FOLDERS = new Set([
    "utils",
    "helpers",
    "types",
    "constants",
    "services",
    "common",
]);
// A generated file (schema.gen.ts and the like) is not our code: not checked.
const GENERATED_FILE = /\.gen\.tsx?$/;

// CSS colour names (CSS Color Module Level 4). `transparent`, `currentColor` and `inherit` are not colour literals.
const NAMED_COLORS = [
    "aliceblue antiquewhite aqua aquamarine azure beige bisque black blanchedalmond blue blueviolet brown",
    "burlywood cadetblue chartreuse chocolate coral cornflowerblue cornsilk crimson cyan darkblue darkcyan",
    "darkgoldenrod darkgray darkgreen darkgrey darkkhaki darkmagenta darkolivegreen darkorange darkorchid darkred",
    "darksalmon darkseagreen darkslateblue darkslategray darkslategrey darkturquoise darkviolet deeppink",
    "deepskyblue dimgray dimgrey dodgerblue firebrick floralwhite forestgreen fuchsia gainsboro ghostwhite gold",
    "goldenrod gray green greenyellow grey honeydew hotpink indianred indigo ivory khaki lavender lavenderblush",
    "lawngreen lemonchiffon lightblue lightcoral lightcyan lightgoldenrodyellow lightgray lightgreen lightgrey",
    "lightpink lightsalmon lightseagreen lightskyblue lightslategray lightslategrey lightsteelblue lightyellow",
    "lime limegreen linen magenta maroon mediumaquamarine mediumblue mediumorchid mediumpurple mediumseagreen",
    "mediumslateblue mediumspringgreen mediumturquoise mediumvioletred midnightblue mintcream mistyrose moccasin",
    "navajowhite navy oldlace olive olivedrab orange orangered orchid palegoldenrod palegreen paleturquoise",
    "palevioletred papayawhip peachpuff peru pink plum powderblue purple rebeccapurple red rosybrown royalblue",
    "saddlebrown salmon sandybrown seagreen seashell sienna silver skyblue slateblue slategray slategrey snow",
    "springgreen steelblue tan teal thistle tomato turquoise violet wheat white whitesmoke yellow yellowgreen",
]
    .join(" ")
    .replaceAll(" ", "|");

const COLOR_LITERAL =
    /#[0-9a-fA-F]{3,8}\b|\b(?:rgba?|hsla?|hwb|lab|lch|oklab|oklch|color)\(/;
// In CSS a colour name is searched only in a property value (after the colon), not in selectors.
const CSS_NAMED_COLOR = new RegExp(
    `:[^;{}]*(?<![\\w.#-])(?:${NAMED_COLORS})(?![\\w-])`,
    "i",
);
// In TS: a string literal that is entirely a colour name ('red', "white"), as in sx or style.
const TS_NAMED_COLOR = new RegExp(`(['"\`])(?:${NAMED_COLORS})\\1`, "i");
// Sizes with units; only 0 (with any unit) and 1px are allowed.
const SIZE_LITERAL = /(?<![\w.-])(\d*\.?\d+)(px|rem|em)\b/g;
const STYLED_CALL = /\bstyled\s*\(/;

if (!existsSync(srcDir)) {
    console.error(`No folder ${srcDir}`);
    process.exit(2);
}

/** All files and folders under src (full paths). */
function walk(dir) {
    const files = [];
    const folders = [];
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) {
            folders.push(full);
            const nested = walk(full);
            files.push(...nested.files);
            folders.push(...nested.folders);
        } else {
            files.push(full);
        }
    }
    return { files, folders };
}

/** Replaces comment characters with spaces and keeps line breaks, so line numbers do not shift. */
function blank(text) {
    return text.replace(/[^\n]/g, " ");
}

/** CSS: cuts out block comments. */
function stripCssComments(text) {
    return text.replace(/\/\*[\s\S]*?\*\//g, blank);
}

/** TS/TSX: cuts out `//` and `/* … *\/`, leaving string literals intact (URLs in them may contain `//`). */
function stripTsComments(text) {
    let result = "";
    let index = 0;
    while (index < text.length) {
        const char = text[index];
        const next = text[index + 1];
        if (char === "/" && next === "/") {
            const end = text.indexOf("\n", index);
            const stop = end === -1 ? text.length : end;
            result += blank(text.slice(index, stop));
            index = stop;
        } else if (char === "/" && next === "*") {
            const end = text.indexOf("*/", index + 2);
            const stop = end === -1 ? text.length : end + 2;
            result += blank(text.slice(index, stop));
            index = stop;
        } else if (char === "'" || char === '"' || char === "`") {
            // A string up to the matching quote; escaped characters are skipped.
            let stop = index + 1;
            while (
                stop < text.length &&
                text[stop] !== char &&
                !(char !== "`" && text[stop] === "\n")
            ) {
                stop += text[stop] === "\\" ? 2 : 1;
            }
            result += text.slice(index, stop + 1);
            index = stop + 1;
        } else {
            result += char;
            index += 1;
        }
    }
    return result;
}

const relative = (full) =>
    path.relative(repoRoot, full).split(path.sep).join("/");
const isInside = (folder, full) =>
    !path.relative(folder, full).startsWith("..");

const { files, folders } = walk(srcDir);
const violations = { W4: [], W30: [] };

// W4. Catch-all folders.
for (const folder of folders) {
    if (FORBIDDEN_FOLDERS.has(path.basename(folder).toLowerCase())) {
        violations.W4.push(
            `${relative(folder)} [W4] catch-all folder: place by subject next to the owner`,
        );
    }
}

for (const file of files) {
    if (GENERATED_FILE.test(file)) continue;

    const isModuleCss = file.endsWith(".module.css");
    const isCss = file.endsWith(".css");
    const isTs = /\.tsx?$/.test(file);
    const insideStyles = isInside(stylesDir, file);

    // W4. Only TypeScript in src.
    if (/\.jsx?$/.test(file)) {
        violations.W4.push(
            `${relative(file)} [W4] JavaScript file in src: write TypeScript (.ts / .tsx)`,
        );
        continue;
    }

    // W30. Global styles only in src/styles/, the rest are CSS modules.
    if (isCss && !isModuleCss && !insideStyles) {
        violations.W30.push(
            `${relative(file)} [W30] global .css outside src/styles/: make it <Name>.module.css`,
        );
    }

    // W30. Every .module.css has a sibling .tsx with the same base name.
    if (isModuleCss) {
        const sibling = file.replace(/\.module\.css$/, ".tsx");
        if (!existsSync(sibling)) {
            violations.W30.push(
                `${relative(file)} [W30] no sibling ${path.basename(sibling)}`,
            );
        }
    }

    if (!isCss && !isTs) continue;

    const source = readFileSync(file, "utf8");
    const lines = (
        isCss ? stripCssComments(source) : stripTsComments(source)
    ).split(/\r?\n/);
    lines.forEach((line, index) => {
        const where = `${relative(file)}:${index + 1}`;

        // W30. Colours only in the theme (src/styles/).
        if (!insideStyles) {
            const namedColor = isCss ? CSS_NAMED_COLOR : TS_NAMED_COLOR;
            if (COLOR_LITERAL.test(line) || namedColor.test(line)) {
                violations.W30.push(
                    `${where} [W30] colour literal outside src/styles/: take the colour from tokens`,
                );
            }
        }

        // W30. Sizes in CSS modules are token variables; literals only 0 and 1px.
        // A `@container` condition takes no variables.
        if (isModuleCss && !line.trimStart().startsWith("@container")) {
            for (const [literal, amount, unit] of line.matchAll(SIZE_LITERAL)) {
                const isAllowed =
                    Number(amount) === 0 ||
                    (Number(amount) === 1 && unit === "px");
                if (!isAllowed) {
                    violations.W30.push(
                        `${where} [W30] size ${literal} as a literal: ` +
                            "take it from token variables (var(--…))",
                    );
                }
            }
        }

        // W30. styled() is not used.
        if (isTs && STYLED_CALL.test(line)) {
            violations.W30.push(
                `${where} [W30] styled(): use the theme or .module.css`,
            );
        }
    });
}

const all = [...violations.W4, ...violations.W30];

if (!summaryOnly) {
    for (const line of all) console.log(line);
}
console.log(
    `W4: ${violations.W4.length}, W30: ${violations.W30.length}, total: ${all.length}`,
);

process.exit(all.length === 0 ? 0 : 1);
