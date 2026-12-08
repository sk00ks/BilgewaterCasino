local root = "../GallywixEmporium/"
local ns = {}
assert(loadfile(root .. "Libs/sha256.lua"))("GallywixEmporium", ns)
assert(loadfile(root .. "Fair.lua"))("GallywixEmporium", ns)

local vectors = {
  [""] = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  ["abc"] = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  ["abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"] = "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  [string.rep("a", 1000)] = "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3",
}
for msg, want in pairs(vectors) do
  local got = ns.sha256(msg)
  assert(got == want, ("sha256 mismatch for len %d: %s"):format(#msg, got))
end
print("sha256 test vectors: OK")

local chain = ns.Fair.BuildChain(20)
for k = 1, 20 do assert(ns.Fair.VerifyLink(chain[k], chain[k - 1])) end
assert(not ns.Fair.VerifyLink(ns.Fair.NewSecret(), chain[0]))
print("hash chain verify: OK")

local a = ns.Fair.Stream(chain[1], "player", 1)
local b = ns.Fair.Stream(chain[1], "player", 1)
local sum = 0
for i = 1, 4000 do
  local x, y = a(), b()
  assert(x == y and x >= 0 and x < 1)
  sum = sum + x
end
print(("stream deterministic: OK (mean %.4f)"):format(sum / 4000))
