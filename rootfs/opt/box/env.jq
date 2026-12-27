# The values of a project, one "NAME: value" in each line: the simple part of YAML. For jq, in box and in init; messages never show a value.
def name_error: if test("^[A-Za-z][A-Za-z0-9_]*\\z") | not then "a name is made of A-Z, a-z, 0-9 and _, and starts with a letter"
  elif test("^(PATH|HOME|USER|LOGNAME|SHELL|LOGINS|ORCA_.*)\\z") then "\(.) belongs to the project itself; choose another name" else empty end;
def lines: [inputs | sub("\r\\z"; "")] | if .[0] then .[0] |= ltrimstr("\ufeff") else . end;

# The text after "NAME:". null: there is no value. Only text, so no numbers or yes and no as in YAML.
def value: "text after the closing quote, or no closing quote; a value ends in the line where it begins" as $open
  | if test("^\\s*(#|\\z)") then null else sub("^\\s+"; "")
  | if startswith("\"") then ([capture("^(?<v>\"([^\"\\\\]|\\\\.)*\")\\s*(\\s#.*)?\\z")][0] // error($open)) | .v | try fromjson catch error("after a \\ only one of \" \\ / n r t b f u is possible; in single quotes a \\ is only itself")
    elif startswith("'") then ([capture("^'(?<v>([^']|'')*)'\\s*(\\s#.*)?\\z")][0] // error($open)) | .v | gsub("''"; "'")
    elif test("^[|>]") then error("values of several lines are not supported; in double quotes \\n is a new line")
    elif test("^[\\[{]") then error("lists and nested values are not supported; if this is plain text, put it in quotes")
    elif test("^([\\]},&*!%@`#]|[-?:](\\s|\\z))") then error("a value that begins with this sign must be in quotes")
    else sub("\\s+#.*\\z"; "") | sub("\\s+\\z"; "") | if test(":(\\s|\\z)") then error("a value with a colon and a space after it, or at its end, must be in quotes") else . end end
  | if test("\u0000") then error("a value cannot have a \\u0000") elif test("\ufffd") then error("this is not UTF-8") else . end end;

def parse: reduce (to_entries[] | select(.value | test("^\\s*(#|\\z)") | not)) as {key: $i, value: $l} ({}; . as $all | try (
    if $l | test("^\\s") then error("a line must not begin with a space; nested values and values of several lines are not supported")
    elif $l | test("^-(\\s|\\z)") then error("lists are not supported")
    else ([$l | capture("^(?<n>[^\\s:#\"']+):(?<v>.*)\\z")][0] // error("this must look like NAME: value")) as {$n, $v}
      | if $v | test("^\\S") then error("after the colon a space is missing") else . end
      | ([$n | name_error][0] // empty | error(.)), (if has($n) then error("\($n) is there twice") else .[$n] = ($v | value) end) end
  ) catch error("line \($i + 1): \(.)"));
def env_values: lines | parse | with_entries(select(.value != null));

# The lines again, with a default where the file has no value.
def complete($needs): lines as $l | ($l | parse) as $v | [$needs[] | select(.default != null and $v[.name] == null)] as $d
  | ($l[] | select(. as $x | any($d[]; .name as $n | $x | startswith($n + ":")) | not)), ($d[] | "\(.name): \(.default | tojson)\(if .for then "      # " + (.for | gsub("\\s+"; " ")) else "" end)");
