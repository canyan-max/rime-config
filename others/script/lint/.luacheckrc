std = "lua54"

globals = {
  "Candidate",
  "Component",
  "ConfigValue",
  "DictEntry",
  "KeyEvent",
  "KeySequence",
  "LevelDb",
  "Memory",
  "Opencc",
  "Projection",
  "ReverseLookup",
  "Schema",
  "Segment",
  "Set",
  "ShadowCandidate",
  "Spans",
  "Switcher",
  "TableDb",
  "UniquifiedCandidate",
  "UserDb",
  "yield",
  "log",
  "rime_api",
  "ReverseDb",
  "metatable"
}

ignore = {
  "111",
  "121",
  "142",
  "143",
  "211",
  "212",
  "631",
}

files["lua/cold_word_drop/logger.lua"] = {
  ignore = {
    "311",
  },
}
