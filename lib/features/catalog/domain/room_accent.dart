/// Teto do `integer` (int4) do Postgres. A paleta da agenda é ARGB
/// (`0xFFrrggbb`), por volta de 4,28 bilhões, e não cabe nessa coluna.
const int roomAccentInt4Max = 2147483647;

/// RGB de 24 bits para gravar em `rooms.accent`. Zero continua sem cor.
/// O mesmo número cabe no int4 de hoje e num bigint, se a coluna mudar.
int roomAccentForColumn(int accent) {
  if (accent == 0) return 0;
  return accent & 0xFFFFFF;
}

/// Devolve ARGB opaco para a tela. Zero continua sem cor.
/// Valor já opaco, RGB de 24 bits ou inteiro antigo acima de `0xFFFFFF`
/// (a coluna em bigint) volta a mesma cor. O alfa gravado não importa.
int roomAccentFromColumn(int stored) {
  if (stored == 0) return 0;
  return 0xFF000000 | (stored & 0xFFFFFF);
}
