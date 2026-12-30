# Hermes uploads new files before deleting the old ones. Only index the
# version announced in the release title, with one package per target.
def one($prefix; $suffix):
  [.assets[] | select(.name | startswith($prefix) and endswith($suffix))]
  | if length == 1 then .[0] else error("expected one " + $prefix + "*" + $suffix) end;

if .tag_name != "nightly" or .draft or .prerelease != true then
  error("expected the public Hermes nightly prerelease")
else . end
| ((.name // "") | ltrimstr("Hermes nightly (v") | rtrimstr(")")) as $v
| if ($v | test("^[0-9]+[.][0-9]+[.][0-9]+[+][0-9]{14}[.][a-f0-9]{7}$") | not)
  then error("unexpected Hermes nightly version") else . end
| .assets = [
    one("hermes-streaming-" + $v + "-"; "-x86_64.pkg.tar.zst"),
    (("43", "44", "45") as $fc | one("hermes-" + $v + "-"; ".fc" + $fc + ".x86_64.rpm")),
    (("24.04", "26.04") as $ubuntu | one("hermes_" + $v + "_"; "ubuntu" + $ubuntu + "_amd64.deb"))
  ]
