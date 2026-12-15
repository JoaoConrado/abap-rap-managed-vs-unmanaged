# Passos manuais no ADT

O gerador abapGit usado neste repositório não serializa metadata extension (DDLX) nem service
binding (SRVB). Esses objetos são criados no ADT; os fontes das metadata extensions estão nesta
pasta. Não há access control (DCLS): as views usam `@AccessControl.authorizationCheck: #NOT_REQUIRED`.

## Ordem

1. Pull do repositório no pacote `ZRAP02_MANAGED_JLC` (subpacote de `ZLOCAL`).
2. Ativar de baixo para cima:
   1. classe de mensagem `ZAPONT_JLC`, domínio `ZD_APONT_ID_JLC` e tabelas `ZTAPONT_JLC` e
      `ZTAPLEG_JLC`;
   2. objeto de lock `EZAPLEG_JLC` e objeto de number range `ZAPLEG_JLC`;
   3. exceção `ZCX_APONT_LEGADO_JLC`, interfaces `ZIF_APONT_LEGADO_JLC` e
      `ZIF_APONT_NUMERADOR_JLC` e classe `ZCL_APONT_LEGADO_JLC`;
   4. views `ZI_APONT_JLC`, `ZI_APONT_U_JLC`, `ZI_APONT_S_JLC`;
   5. projeções `ZC_APONT_JLC`, `ZC_APONT_U_JLC`, `ZC_APONT_S_JLC`;
   6. behavior definitions `ZI_*` e depois `ZC_*` (as três de cada);
   7. behavior pools `ZBP_I_APONT_JLC`, `ZBP_I_APONT_U_JLC`, `ZBP_I_APONT_S_JLC`.

   Se a ativação em massa reclamar de dependência circular entre BDEF e behavior pool, ativar
   os dois juntos (selecionar ambos em *Activate inactive objects*).
3. Intervalo do number range. O abapGit leva só o objeto `ZAPLEG_JLC`; o intervalo é dado de
   runtime e não viaja. Criar o intervalo `01` pelo app *Manage Number Range Intervals* ou por
   uma classe de console com `cl_numberrange_intervals=>create`, de `0000000001` a
   `9999999999`. Se `ZTAPLEG_JLC` já tiver registros, começar o intervalo acima do maior
   `APONT_ID`: o legado recusa número já gravado (mensagem `ZAPONT_JLC 004`), mas é melhor não
   depender disso. Sem intervalo, o create devolve a mensagem `ZAPONT_JLC 009`.
4. Metadata extensions: *New > Other ABAP Repository Object > Metadata Extension*, uma para
   cada arquivo `*.ddlx.asddlxs` desta pasta, com o mesmo nome da projeção, colando o conteúdo.
5. Service definition `ZSFSD_APONT_JLC`: ativar.
6. Service binding: *New > Service Binding*, nome `ZSBD_APONT_O4_JLC`, tipo
   OData V4 - UI, service definition `ZSFSD_APONT_JLC`. Ativar e clicar em Publish.
7. Preview: no binding, selecionar cada entidade (`Apontamento`, `ApontamentoUnmanaged`,
   `ApontamentoUnmanagedSave`) e clicar em *Preview*. As variantes B e C mostram os mesmos
   dados, porque gravam na mesma tabela `ZTAPLEG_JLC` através do legado.

## Testes unitários

Rodar com *Run As > ABAP Unit Test* e conferir que os métodos aparecem na saída (resultado
vazio não conta como verde):

- `ZCL_APONT_LEGADO_JLC`: `next_id_usa_numerador`, `create_usa_numero_gerado`,
  `create_rejeita_numero_usado`, `create_e_save_grava`, `create_rejeita_horas`,
  `update_respeita_controle`, `update_id_inexistente`, `delete_de_criado_nao_grava`,
  `read_ve_buffer_antes_banco`, `save_sem_linha_sinaliza`.
- `ZBP_I_APONT_JLC`: `criar_valido_grava`, `rejeita_horas_zero`, `rejeita_horas_acima_24`,
  `rejeita_data_futura`.
- `ZBP_I_APONT_U_JLC`: `criar_valido_grava`, `criar_rejeita_horas`, `eliminar_inexistente`.
- `ZBP_I_APONT_S_JLC`: `criar_valido_grava`, `rejeita_projeto_vazio`, `rejeita_id_existente`.

Os testes de B, C e do legado trocam a fonte de números por um dublê
(`ZCL_APONT_LEGADO_JLC=>set_numerador`), então rodam sem o intervalo do passo 3.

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
- `RAISE SHORTDUMP` na fase de save. Uso em `save_modified` (C) e em `save` (B) quando o legado
  recusa ou não acha a linha. A instrução já era usada no método `lock` e faz parte do ABAP for
  Cloud Development até onde sei, mas a consulta ao MCP não trouxe nada específico sobre a fase
  de save. Se o ATC reclamar, a alternativa é deixar a mensagem em `reported` e ler isso como
  defeito conhecido: o commit seguiria sem gravar.
- `cl_numberrange_runtime=>number_get`. Assinatura usada: `nr_range_nr`, `object` e
  `IMPORTING number`, capturando `cx_number_ranges`. A conversão de `number` (texto com zeros à
  esquerda) para o NUMC 10 do `APONT_ID` assume que o intervalo cabe em 10 dígitos, que é o
  tamanho do domínio `ZD_APONT_ID_JLC` do objeto.
- XML do number range (`zapleg_jlc.nrob.xml`). Gerado pelo MCP com buffer de 10 números
  (`BUFFER`/`NOIVBUFFER`). O buffer só aumenta os buracos da sequência; se o pull reclamar dos
  campos, tirar os dois.
- Lock nos testes EML da B. O `eliminar_inexistente` passa pelo método `lock`, que chama o
  enqueue real (não há dublê para `cl_abap_lock_object_factory`). Deve funcionar com
  `RISK LEVEL HARMLESS`, porque o lock cai no fim da LUW do teste, mas não confirmei.
- Validações na C sem `persistent table`. As quatro validações on save leem pelo
  `READ ENTITIES IN LOCAL MODE` e pelo `read( )` do legado; assumi que o managed sem tabela
  persistente lê o próprio buffer, como na variante A.
- Saver do unmanaged. A referência interna diz para não declarar `lsc_` em BO unmanaged; isso
  vale para BO só com actions. Com CRUD, o padrão SAP exige `lsc_` herdando de
  `cl_abap_behavior_saver` com `finalize`, `check_before_save`, `save`, `cleanup` e
  `cleanup_finalize` (é o que está no código).
- `GET TIME STAMP FIELD` em `ZCL_APONT_LEGADO_JLC=>agora`: faz parte da linguagem ABAP Cloud
  até onde sei. Alternativa: `CONVERT UTCLONG utclong_current( ) INTO TIME STAMP rv_ts TIME ZONE 'UTC'`.
- DML no dublê. Os testes da classe legado fazem `INSERT`/`UPDATE`/`DELETE` via `save( )`
  com `cl_osql_test_environment`; assumi que o dublê intercepta DML além de `SELECT`.
- Idioma original `P` nos XMLs: mesmas observações do abap-rap-managed-draft (trocar para `E`
  se o pull reclamar). `ABAP_LANGU_VERSION` dos BDEF já está `5`.
