///|
pub fn valid_token(s : StringView) -> Bool {
  !s.is_empty() &&
  !s.has_prefix("-") &&
  !s.has_prefix(".") &&
  s
  .iter()
  .all(c => {
    (c >= 'a' && c <= 'z') ||
    (c >= 'A' && c <= 'Z') ||
    (c >= '0' && c <= '9') ||
    c == '-' ||
    c == '_' ||
    c == '.'
  })
}
