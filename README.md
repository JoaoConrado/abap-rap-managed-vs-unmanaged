# Managed x unmanaged

[![abaplint](https://github.com/JoaoConrado/abap-rap-managed-vs-unmanaged/actions/workflows/abaplint.yml/badge.svg)](https://github.com/JoaoConrado/abap-rap-managed-vs-unmanaged/actions/workflows/abaplint.yml)

O mesmo BO, um apontamento de horas, feito de três jeitos no RAP para comparar quem faz o quê.
Segundo projeto da trilha.

- A: managed puro, com tabela própria (`ZTAPONT_JLC`)
- B: unmanaged em cima de uma classe "legada" no estilo BAPI (`ZCL_APONT_LEGADO_JLC`)
- C: managed with unmanaged save, em cima da mesma classe legada

A classe legada simula um sistema antigo: tabela com chave numérica (`ZTAPLEG_JLC`), buffer
próprio, estrutura de controle por campo no update (igual às `...X` das BAPIs) e um `save( )`
que não faz commit. Ela implementa `ZIF_APONT_LEGADO_JLC`, e os behavior pools dependem só da
interface.

## Comparação

| | A managed | B unmanaged | C unmanaged save |
|---|---|---|---|
| CRUD e buffer | framework | handler + legado | framework |
| gravação | framework | `lsc_~save` chama o legado | `save_modified` chama o legado |
| numeração | UUID managed | legado, no `create` | `early numbering` pelo legado |
| lock | automático | `EZAPLEG_JLC` no método `lock` | o mesmo da B (`lock master unmanaged`) |
| linhas no behavior pool | 53 | 160 | 134 |

Contei as linhas nos `locals_imp`, sem comentário e sem linha em branco. Na B e na C quase tudo
é cola: converter estrutura do RAP em estrutura do legado e mensagem do legado em
`failed`/`reported`.

## Quando usar cada uma

A serve para objeto novo com tabela própria. B é para quando já existe uma API com buffer e
regras próprias e ela precisa mandar na transação inteira. C é o caso mais comum no dia a dia:
quero buffer, etag, validação e até draft do RAP, mas a gravação tem que passar por uma BAPI que
já existe. O custo é que a API antiga precisa aceitar gravar tudo de uma vez no final, e não
pode falhar ali. Por isso as validações ficam no BO.

## Detalhes

- Na B a `lsc_` é completa (`finalize`, `check_before_save`, `save`, `cleanup`,
  `cleanup_finalize`). Unmanaged com CRUD precisa disso; a regra de não declarar saver vale para
  BO que só tem actions.
- O legado é singleton porque o handler e o saver da mesma LUW precisam ver o mesmo buffer. O
  `set_instance( )` existe para injetar dublê nos testes.
- O lock usa `cl_abap_lock_object_factory`, que é o que está liberado no ABAP Cloud
  (`ENQUEUE_*` direto não está).
- A numeração é `MAX + 1`, que não aguenta usuários simultâneos. O próximo passo seria late
  numbering com number range, que não fiz aqui.

## Como subir

Pacote `ZRAP02_MANAGED_JLC` debaixo de `ZLOCAL`, pull pelo abapGit e o
[adt/MANUAL.md](adt/MANUAL.md) para as metadata extensions e o service binding.

## Testes

A classe legada tem 8 testes com a tabela dublada e o behavior pool da A tem 4 testes via EML.
B e C não têm teste próprio porque a regra delas está no legado; o roteiro de teste manual está
no MANUAL.

## Situação

Escrito antes de ativar na trial. O ponto mais incerto é a variante C sem `persistent table`; o
resto está no fim do MANUAL.
