const plugin = require("tailwindcss/plugin")
const fs = require("fs")
const path = require("path")

// Espessura do traço. O Tabler desenha em 2; o Heroicons que usávamos antes era
// 1.5. Como os ícones entram como `mask-image`, o CSS não alcança o stroke lá
// dentro - a troca tem que ser feita aqui, reescrevendo o atributo antes de
// codificar o SVG. Mexeu aqui, rode `mix assets.build`.
const STROKE_WIDTH = "1.25"

module.exports = plugin(function({matchComponents, theme}) {
  let iconsDir = path.join(__dirname, "../../deps/tabler_icons/icons")
  let values = {}
  let icons = [
    ["", "/outline"],
    ["-filled", "/filled"]
  ]
  icons.forEach(([suffix, dir]) => {
    fs.readdirSync(path.join(iconsDir, dir)).forEach(file => {
      let name = path.basename(file, ".svg") + suffix
      values[name] = {name, fullPath: path.join(iconsDir, dir, file)}
    })
  })
  matchComponents({
    "ti": ({name, fullPath}) => {
      // Os SVGs do Tabler vêm com um comentário de metadados no topo; sem
      // remover, ele vai inteiro para dentro do data URI.
      let content = fs.readFileSync(fullPath).toString()
        .replace(/<!--[\s\S]*?-->/g, "")
        .replace(/stroke-width="[^"]*"/g, `stroke-width="${STROKE_WIDTH}"`)
        .replace(/\r?\n|\r/g, "")
        .trim()
      content = encodeURIComponent(content)
      return {
        [`--ti-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
        "-webkit-mask": `var(--ti-${name})`,
        "mask": `var(--ti-${name})`,
        "mask-repeat": "no-repeat",
        // Os SVGs do Tabler declaram width/height="24", ou seja, têm tamanho
        // intrínseco. Sem mask-size a máscara não escala e fica CORTADA em
        // qualquer caixa != 24px. (Os do Heroicons só tinham viewBox, por isso
        // o plugin original não precisava disto.)
        "-webkit-mask-size": "contain",
        "mask-size": "contain",
        "-webkit-mask-position": "center",
        "mask-position": "center",
        "background-color": "currentColor",
        "vertical-align": "middle",
        "display": "inline-block",
        "width": theme("spacing.6"),
        "height": theme("spacing.6")
      }
    }
  }, {values})
})
