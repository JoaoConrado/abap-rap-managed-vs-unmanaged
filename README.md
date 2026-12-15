# Managed x unmanaged

[![abaplint](https://github.com/JoaoConrado/abap-rap-managed-vs-unmanaged/actions/workflows/abaplint.yml/badge.svg)](https://github.com/JoaoConrado/abap-rap-managed-vs-unmanaged/actions/workflows/abaplint.yml)

O mesmo BO, um apontamento de horas, feito de três jeitos no RAP para comparar quem faz o quê.
Segundo projeto da trilha.

- A: managed puro, com tabela própria (`ZTAPONT_JLC`)
- B: unmanaged em cima de uma classe "legada" no estilo BAPI (`ZCL_APONT_LEGADO_JLC`)
- C: managed with unmanaged save, em cima da mesma classe legada

A classe legada simula um sistema antigo: tabela com chave numérica (`ZTAPLEG_JLC`), buffer
próprio, estrutura de controle por campo no update (igual às `...X` das BAPIs), mensagens no
formato T100 (classe `ZAPONT_JLC`) e um `save( )` que não faz commit. Ela implementa
`ZIF_APONT_LEGADO_JLC`, e os behavior pools dependem só da interface.

## Comparação

| | A managed | B unmanaged | C unmanaged save |
|---|---|---|---|
| CRUD e buffer | framework | handler + legado | framework |
| gravação | framework | `lsc_~save` chama o legado | `save_modified` chama o legado |
| numeração | UUID managed | number range do legado, no `create` | `early numbering` pelo number range do legado |
| lock | automático | `EZAPLEG_JLC` no método `lock` | o mesmo da B (`lock master unmanaged`) |
| validação | no BO | no legado | no BO, repetindo as regras do legado |
| linhas no behavior pool | 63 | 190 | 191 |

Contei as linhas nos `locals_imp`, sem comentário e sem linha em branco. Na B e na C quase tudo
é cola: converter estrutura do RAP em estrutura do legado e mensagem do legado em
`failed`/`reported`.

## Quando usar cada uma

A serve para objeto novo com tabela própria. B é para quando já existe uma API com buffer e
regras próprias e ela precisa mandar na transação inteira. C é o caso mais comum no dia a dia:
quero buffer, etag, validação e até draft do RAP, mas a gravação tem que passar por uma BAPI que
já existe. O custo é que a API antiga precisa aceitar gravar tudo de uma vez no final, e não
pode falhar ali: `save_modified` não tem `failed`, e um erro só em `reported` deixaria o commit
seguir sem gravar nada. Por isso toda regra que o legado checa (data, projeto, horas, id
repetido) está repetida como validação on save no BO, e uma recusa do legado dentro de
`save_modified` é tratada como defeito: `RAISE SHORTDUMP`, que derruba a LUW inteira. É por isso
também que a C ficou com mais linhas que a B.

## Detalhes

- Na B a `lsc_` é completa (`finalize`, `check_before_save`, `save`, `cleanup`,
  `cleanup_finalize`). Unmanaged com CRUD precisa disso; a regra de não declarar saver vale para
  BO que só tem actions.
- O legado é singleton porque o handler e o saver da mesma LUW precisam ver o mesmo buffer. O
  `set_instance( )` existe para injetar dublê nos testes.
- O lock usa `cl_abap_lock_object_factory`, que é o que está liberado no ABAP Cloud
  (`ENQUEUE_*` direto não está).
- A numeração vem do objeto de number range `ZAPLEG_JLC` por `cl_numberrange_runtime=>number_get`.
  O `MAX + 1` de antes dava o mesmo número para duas sessões que criassem ao mesmo tempo. A fonte
  de números está atrás de `ZIF_APONT_NUMERADOR_JLC` para os testes injetarem uma sequência fixa
  (`set_numerador`), porque o number range não é dublado pelo `cl_osql_test_environment`.
- Na C mantive early numbering. Late numbering (`adjust_numbers` no saver) só tiraria o número do
  range dentro do save, então create descartado ou recusado pela validação não queimaria número e
  a sequência não teria buraco. Em troca, durante a interação a chave fica vazia e o consumidor
  trabalha com a chave provisória (`%pid`), e eu não tenho como conferir sem sistema como o
  OData V4 sem draft devolve essa troca de chave ao Fiori. Buraco em número de apontamento não
  incomoda ninguém, então ficou como próximo passo.
- O `save( )` do legado confere `sy-dbcnt` do `UPDATE` e do `DELETE`. Registro apagado por fora
  entre a leitura e o save levanta `ZCX_APONT_LEGADO_JLC` em vez de sumir calado; nos savers isso
  vira `RAISE SHORTDUMP`.
- `cleanup_finalize` (B e C) não mexe no legado: ele roda quando a validação recusa o save e a
  transação RAP continua viva, então o buffer do legado tem de continuar lá. O descarte fica no
  `cleanup` da B, que roda depois do save e no `ROLLBACK ENTITIES`. Na C o buffer do legado só é
  preenchido dentro de `save_modified` e esvaziado pelo próprio `save( )`.

## Como subir

Pacote `ZRAP02_MANAGED_JLC` debaixo de `ZLOCAL`, pull pelo abapGit e o
[adt/MANUAL.md](adt/MANUAL.md) para as metadata extensions e o service binding.

## Testes

A classe legada tem 10 testes com a tabela dublada. Os três behavior pools têm testes via EML:
4 na A, que conferem também a mensagem e o campo marcado em `reported`, e 3 em cada uma da B e da
C, com o legado de verdade sobre a tabela dublada e a fonte de números injetada. O roteiro de
teste manual (etag, controle por campo) está no MANUAL.

## Situação

Escrito antes de ativar na trial. O ponto mais incerto é a variante C sem `persistent table`; o
resto está no fim do MANUAL.
