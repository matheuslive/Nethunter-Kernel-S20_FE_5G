# Regras do projeto (kernel NetHunter r8q)

## Build: resumo de métricas obrigatório

Ao fim de **todo** build (`./build.sh`, `tools/repro-release.sh`, inclusive os
que falharem), exibir no texto final do turno o resumo de métricas do build e do
ccache. Os dois scripts já imprimem o bloco `== metricas: ... ==` no fim
(`tools/build-metrics.sh`); ele fica também em `<objdir>/build-metrics.txt`, e
cada build ganha uma linha em `build/r8q/build-metrics.tsv`.

O resumo leva: resultado, tempo, `-j`, MemAvailable no início, % de hit do
ccache (direct/preproc), misses e os diretórios com mais misses, tamanho do
cache. Comparar com a linha anterior do `.tsv` quando o hit cair.

- Os números vêm só deste build (`CCACHE_STATSLOG`); o `ccache -s` global mistura
  todos os projetos e não serve para isso.
- Hit baixo sem mudança de fonte/.config = investigar: objdir em outra
  profundidade (as chaves guardam `../include` relativo; `out/` e
  `.wt/<x>/out` têm a mesma), toolchain trocado ou `.config` diferente
  (`autoconf.h` entra em todo objeto).
