# Passos manuais no ADT

O gerador abapGit usado neste repositório não serializa metadata extension (DDLX) nem service
binding (SRVB). Esses objetos são criados no ADT; os fontes das metadata extensions estão nesta
pasta. Não há access control (DCLS): as views usam `@AccessControl.authorizationCheck: #NOT_REQUIRED`.

## Ordem

1. Pull do repositório no pacote `ZRAP02_MANAGED_JLC` (subpacote de `ZLOCAL`).
2. Ativar de baixo para cima:
   1. tabelas `ZTAPONT_JLC` e `ZTAPLEG_JLC`;
   2. objeto de lock `EZAPLEG_JLC`;
   3. interface `ZIF_APONT_LEGADO_JLC` e classe `ZCL_APONT_LEGADO_JLC`;
   4. views `ZI_APONT_JLC`, `ZI_APONT_U_JLC`, `ZI_APONT_S_JLC`;
   5. projeções `ZC_APONT_JLC`, `ZC_APONT_U_JLC`, `ZC_APONT_S_JLC`;
   6. behavior definitions `ZI_*` e depois `ZC_*` (as três de cada);
   7. behavior pools `ZBP_I_APONT_JLC`, `ZBP_I_APONT_U_JLC`, `ZBP_I_APONT_S_JLC`.

   Se a ativação em massa reclamar de dependência circular entre BDEF e behavior pool, ativar
   os dois juntos (selecionar ambos em *Activate inactive objects*).
3. Metadata extensions: *New > Other ABAP Repository Object > Metadata Extension*, uma para
   cada arquivo `*.ddlx.asddlxs` desta pasta, com o mesmo nome da projeção, colando o conteúdo.
4. Service definition `ZSFSD_APONT_JLC`: ativar.
5. Service binding: *New > Service Binding*, nome `ZSBD_APONT_O4_JLC`, tipo
   OData V4 - UI, service definition `ZSFSD_APONT_JLC`. Ativar e clicar em Publish.
6. Preview: no binding, selecionar cada entidade (`Apontamento`, `ApontamentoUnmanaged`,
   `ApontamentoUnmanagedSave`) e clicar em *Preview*. As variantes B e C mostram os mesmos
   dados, porque gravam na mesma tabela `ZTAPLEG_JLC` através do legado.

## Testes unitários

Rodar com *Run As > ABAP Unit Test* e conferir que os métodos aparecem na saída (resultado
vazio não conta como verde):

- `ZCL_APONT_LEGADO_JLC`: `next_id_considera_banco`, `next_id_considera_buffer`,
  `create_e_save_grava`, `create_rejeita_horas`, `update_respeita_controle`,
  `update_id_inexistente`, `delete_de_criado_nao_grava`, `read_ve_buffer_antes_banco`.
- `ZBP_I_APONT_JLC`: `criar_valido_grava`, `rejeita_horas_zero`, `rejeita_horas_acima_24`,
  `rejeita_data_futura`.

## Teste manual sugerido (B e C)

1. Criar um apontamento pela entidade `ApontamentoUnmanaged`; anotar o número.
2. Abrir o mesmo número em `ApontamentoUnmanagedSave` e alterar só as horas: a descrição
   deve continuar igual (o `%control` virou a estrutura de controle do legado).
3. Abrir o registro em duas abas e salvar na primeira; salvar na segunda deve falhar por etag.

## Pontos a confirmar na trial

Itens que não consegui verificar sem sistema. Ordenados pelo risco de quebrar a ativação.

- Variante C sem `persistent table`. O BDEF não declara tabela persistente
  (`with unmanaged save`). Não confirmei se o managed, nesse caso, lê os dados pela própria view
  `ZI_APONT_S_JLC` (esperado) ou exige a tabela para leitura. Se a ativação pedir, acrescentar
  `persistent table ztapleg_jlc` e um bloco `mapping for ztapleg_jlc { ... }` como na variante A;
  a gravação continua em `save_modified`.
- `lock master unmanaged` na variante C. Usei porque, sem tabela persistente, o lock genérico
  do managed não tem o que travar. Se a sintaxe pedir `lock master` simples (por exemplo, depois
  de acrescentar a `persistent table`), remover `unmanaged` e o método `lock` do handler.
- Admin field na variante C. Assumi que o managed preenche `LastChangedAt` (anotação
  `@Semantics.systemDateTime.lastChangedAt`) mesmo sem tabela persistente, e o valor é repassado
  ao legado em `save_modified`. Se vier vazio, o legado carimba sozinho; nesse caso o etag
  devolvido ao Fiori pode divergir do banco e o segundo save dá erro 412 (recarregar resolve).
- Chave readonly sem `numbering` na variante B. O padrão `/DMO/` unmanaged faz assim (número
  gerado no create e devolvido em `MAPPED`). Em `strict ( 2 )` pode haver aviso pedindo
  `early numbering`; se virar erro, declarar `early numbering` e mover a geração do número para
  um método `earlynumbering_create`, como na variante C.
- `cl_abap_lock_object_factory`. Assinaturas usadas: `get_instance( iv_name = ... )`,
  `enqueue( it_parameter = VALUE #( ( name = ... value = REF #( ... ) ) ) )`, exceções
  `cx_abap_lock_failure` e `cx_abap_foreign_lock`. Seguem os exemplos SAP de unmanaged em ABAP
  Cloud, mas não foram verificadas no sistema.
- `save_modified` com `reported`. Os erros do legado na fase de save vão para
  `reported-apontamento` usando o campo de chave (`ApontId = ...`) em vez de `%tky`. Não confirmei
  se o tipo `REPORTED LATE` aceita `%msg` nesse ponto; se não aceitar, remover os `APPEND` (as
  validações on save já barram dados inválidos antes de chegar ali).
- Saver do unmanaged. A referência interna diz para não declarar `lsc_` em BO unmanaged; isso
  vale para BO só com actions. Com CRUD, o padrão SAP exige `lsc_` herdando de
  `cl_abap_behavior_saver` com `finalize`, `check_before_save`, `save`, `cleanup` e
  `cleanup_finalize` (é o que está no código).
- `string_table` em `texto_mensagens` (variante B): assumi que o tipo está liberado para ABAP
  Cloud. Alternativa: declarar `TYPES tt_texto TYPE STANDARD TABLE OF string WITH EMPTY KEY`.
- `GET TIME STAMP FIELD` em `ZCL_APONT_LEGADO_JLC=>agora`: faz parte da linguagem ABAP Cloud
  até onde sei. Alternativa: `CONVERT UTCLONG utclong_current( ) INTO TIME STAMP rv_ts TIME ZONE 'UTC'`.
- DML no dublê. Os testes da classe legado fazem `INSERT`/`UPDATE`/`DELETE` via `save( )`
  com `cl_osql_test_environment`; assumi que o dublê intercepta DML além de `SELECT`.
- Idioma original `P` e `ABAP_LANGU_VERSION` `X` nos XMLs de BDEF: mesmas observações do
  abap-rap-managed-draft (trocar para `E` / `5` se o pull reclamar).
