///|
test "UTF-8 chunk boundaries include separators and preserve oversized records" {
  let run = view_fixture(
    (
      #|{"source":"controlled","backend":"wasm-gc","started_ms":"0","toolchain":"moon","packages":[{"name":"a","path":"中文","outcome":"failed","stages":[]},{"name":"b","path":"β","outcome":"failed","stages":[]}]}
    ),
  )
  let data = publication(run)
  assert_eq(data.chunks.length(), 1)
  let size = @utf8.encode(data.chunks[0]).length()
  assert_eq(publication(run, limit=size).chunks, data.chunks)
  let split = publication(run, limit=size - 1)
  assert_eq(split.chunks.length(), 2)
  assert_eq(publication(run, limit=1).chunks, split.chunks)
  assert_true(
    @json.parse(split.targets)
    is {
      "format": 3,
      "targets": [
        { "id": 0, "detail_chunk": 0, .. },
        { "id": 1, "detail_chunk": 1, .. },
      ],
      ..
    },
  )
  assert_true(publication({ ..run, packages: [], }).chunks.is_empty())
  assert_eq(chunk_name(0), "000.json")
  assert_eq(chunk_name(1234), "1234.json")
}
