#!/usr/bin/env node
// Керований файл Harness: у проєкті не правити.
// Перевірка структури й стилів фронтенду, якої не роблять tsc і ESLint.
// Лише читає файли <app>/src, нічого не збирає — можна запускати будь-коли. Залежностей немає.
//
//   node tools/check-web-structure.mjs               — усі перевірки з переліком порушень
//   node tools/check-web-structure.mjs --summary     — лише кількості
//   node tools/check-web-structure.mjs --app=<тека>  — інший фронтенд репозиторію (типово web)
//
// Правила (docs/engineering/code-style-react.md):
//   W4  — загальних тек utils / helpers / types / constants / services / common немає;
//   W4  — у src лише TypeScript: файлів .js / .jsx немає;
//   W30 — кольорових літералів поза src/styles/ немає: #hex, rgb() / hsl() / hwb() / lab() / lch() / oklab() /
//         oklch() / color(), назви кольорів (у CSS — у значеннях, у TS — рядок, що весь є назвою кольору);
//   W30 — у .module.css розміри лише через змінні токенів: літерали px / rem / em — тільки 0 і 1px;
//   W30 — глобальні (не модульні) .css — лише в src/styles/;
//   W30 — виклику styled() немає;
//   W30 — кожен <Name>.module.css має поруч <Name>.tsx.
//
// Коментарі не перевіряються: їх вирізаємо з тексту (зі збереженням номерів рядків), а не відкидаємо рядки за
// першим символом — інакше пропускаються селектори на кшталт `* {` і код після `/* … */` в тому ж рядку.
//
// Код виходу: 0 — порушень немає, 1 — є, 2 — немає теки <app>/src або аргумент невідомий.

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
    console.error(`Невідомий аргумент: ${unknownArgument}`);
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
// Згенерований файл (schema.gen.ts тощо) не наш код: його не перевіряємо.
const GENERATED_FILE = /\.gen\.tsx?$/;

// Назви кольорів CSS (CSS Color Module Level 4). `transparent`, `currentColor` та `inherit` — не літерали кольору.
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
// У CSS назва кольору шукається лише у значенні властивості (після двокрапки), а не в селекторах.
const CSS_NAMED_COLOR = new RegExp(
    `:[^;{}]*(?<![\\w.#-])(?:${NAMED_COLORS})(?![\\w-])`,
    "i",
);
// У TS — рядковий літерал, що повністю є назвою кольору ('red', "white"), як у sx чи style.
const TS_NAMED_COLOR = new RegExp(`(['"\`])(?:${NAMED_COLORS})\\1`, "i");
// Розміри з одиницями; дозволені лише 0 (з будь-якою одиницею) і 1px.
const SIZE_LITERAL = /(?<![\w.-])(\d*\.?\d+)(px|rem|em)\b/g;
const STYLED_CALL = /\bstyled\s*\(/;

if (!existsSync(srcDir)) {
    console.error(`Немає теки ${srcDir}`);
    process.exit(2);
}

/** Усі файли й теки під src (повні шляхи). */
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

/** Замінює символи коментаря пробілами, переноси рядків лишає — номери рядків не зсуваються. */
function blank(text) {
    return text.replace(/[^\n]/g, " ");
}

/** CSS: вирізає блокові коментарі. */
function stripCssComments(text) {
    return text.replace(/\/\*[\s\S]*?\*\//g, blank);
}

/** TS/TSX: вирізає `//` і `/* … *\/`, не чіпаючи рядкових літералів (там можуть бути `//` в адресах). */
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
            // Рядок до парної лапки; екрановані символи пропускаємо.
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

// W4. Загальні теки.
for (const folder of folders) {
    if (FORBIDDEN_FOLDERS.has(path.basename(folder).toLowerCase())) {
        violations.W4.push(
            `${relative(folder)} [W4] загальна тека: розмістити за предметом поруч із власником`,
        );
    }
}

for (const file of files) {
    if (GENERATED_FILE.test(file)) continue;

    const isModuleCss = file.endsWith(".module.css");
    const isCss = file.endsWith(".css");
    const isTs = /\.tsx?$/.test(file);
    const insideStyles = isInside(stylesDir, file);

    // W4. У src лише TypeScript.
    if (/\.jsx?$/.test(file)) {
        violations.W4.push(
            `${relative(file)} [W4] файл JavaScript у src: писати на TypeScript (.ts / .tsx)`,
        );
        continue;
    }

    // W30. Глобальні стилі — лише в src/styles/, решта — CSS-модулі.
    if (isCss && !isModuleCss && !insideStyles) {
        violations.W30.push(
            `${relative(file)} [W30] глобальний .css поза src/styles/: зробити <Name>.module.css`,
        );
    }

    // W30. Кожен .module.css має сусідній .tsx з тією самою основою назви.
    if (isModuleCss) {
        const sibling = file.replace(/\.module\.css$/, ".tsx");
        if (!existsSync(sibling)) {
            violations.W30.push(
                `${relative(file)} [W30] немає сусіднього ${path.basename(sibling)}`,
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

        // W30. Кольори — лише в темі (src/styles/).
        if (!insideStyles) {
            const namedColor = isCss ? CSS_NAMED_COLOR : TS_NAMED_COLOR;
            if (COLOR_LITERAL.test(line) || namedColor.test(line)) {
                violations.W30.push(
                    `${where} [W30] колірний літерал поза src/styles/: брати колір із токенів`,
                );
            }
        }

        // W30. Розміри в CSS-модулях — змінні токенів; літерали лише 0 і 1px. Умова `@container` змінних не приймає.
        if (isModuleCss && !line.trimStart().startsWith("@container")) {
            for (const [literal, amount, unit] of line.matchAll(SIZE_LITERAL)) {
                const isAllowed =
                    Number(amount) === 0 ||
                    (Number(amount) === 1 && unit === "px");
                if (!isAllowed) {
                    violations.W30.push(
                        `${where} [W30] розмір ${literal} літералом: взяти зі змінних токенів (var(--…))`,
                    );
                }
            }
        }

        // W30. styled() не використовується.
        if (isTs && STYLED_CALL.test(line)) {
            violations.W30.push(
                `${where} [W30] styled(): використати тему чи .module.css`,
            );
        }
    });
}

const all = [...violations.W4, ...violations.W30];

if (!summaryOnly) {
    for (const line of all) console.log(line);
}
console.log(
    `W4: ${violations.W4.length}, W30: ${violations.W30.length}, разом: ${all.length}`,
);

process.exit(all.length === 0 ? 0 : 1);
