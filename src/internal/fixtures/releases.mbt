///|
using @plan {type Archive}

///|
pub let community : Array[Archive] = [
  {
    name: "moonbit-community/prettyprinter",
    version: "0.4.12",
    checksum: "5308dcb3a7a456096fa0939e57d88f2fcb58650b663e4245c78798beb4e51d1f",
  },
  {
    name: "Milky2018/xml",
    version: "0.6.1",
    checksum: "6427139625e62bdf1cd2e30ef9f6806c0503cecc1b2bfd6c9653ee9dc52f1b7b",
  },
  {
    name: "moonbitlang/lexer",
    version: "0.4.5",
    checksum: "40dc8d18fdbea9fc0915014b40acb045df05d482deda3a496b5dfdbe30fbd71d",
  },
  {
    name: "moonbitlang/moon_config",
    version: "0.4.6",
    checksum: "071475d523b5575dab65da3be87eadb92d3556f923ef9a5ffcd0df7aa32b8228",
  },
]

///|
/// The controlled demo builds this generator from already generated sources.
let generator : Archive = {
  name: "moonbitlang/yacc",
  version: "0.7.26",
  checksum: "1834eeb7a6a2ab9cbbe1cbfdb2bc3df43fe296b5dfe89ec53cd2802a747657a7",
}

///|
/// Inputs exclusive to the offline demonstration.
pub let bootstrap : Array[Archive] = [
  generator,
  {
    name: "moonbitlang/async",
    version: "0.22.4",
    checksum: "2ffdb85cb229cfe9219161a7f2b959215a79a0d75b7e642cb346713f168a1457",
  },
]
