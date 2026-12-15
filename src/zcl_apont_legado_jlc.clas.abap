"! "Sistema legado" simulado: faz o papel de uma BAPI com buffer próprio.
"! Singleton para que handlers e saver da mesma LUW enxerguem o mesmo buffer.
CLASS zcl_apont_legado_jlc DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.
    INTERFACES zif_apont_legado_jlc.

    "! Fábrica: devolve sempre a mesma instância na sessão.
    CLASS-METHODS get_instance
      RETURNING VALUE(ro_instance) TYPE REF TO zif_apont_legado_jlc.

    "! Ponto de injeção: permite trocar a implementação (ex.: dublê em teste
    "! do behavior pool). Passar uma referência vazia volta ao padrão.
    CLASS-METHODS set_instance
      IMPORTING io_instance TYPE REF TO zif_apont_legado_jlc.

    "! Ponto de injeção da fonte de números. Sem injeção (ou passando
    "! referência vazia) vale o number range ZAPLEG_JLC. Os testes usam para
    "! ter números previsíveis sem depender do intervalo do sistema.
    CLASS-METHODS set_numerador
      IMPORTING io_numerador TYPE REF TO zif_apont_numerador_jlc.

  PRIVATE SECTION.
    CONSTANTS:
      BEGIN OF gc_operacao,
        criar    TYPE c LENGTH 1 VALUE 'C',
        alterar  TYPE c LENGTH 1 VALUE 'U',
        eliminar TYPE c LENGTH 1 VALUE 'D',
      END OF gc_operacao.

    TYPES:
      BEGIN OF ty_buffer.
        INCLUDE TYPE zif_apont_legado_jlc=>ty_dados.
    TYPES:
        operacao TYPE c LENGTH 1,
      END OF ty_buffer.
    " Chave única por id: uma linha por apontamento, com a operação pendente.
    TYPES tt_buffer TYPE SORTED TABLE OF ty_buffer WITH UNIQUE KEY apont_id.

    CLASS-DATA go_instance  TYPE REF TO zif_apont_legado_jlc.
    CLASS-DATA go_numerador TYPE REF TO zif_apont_numerador_jlc.

    DATA mt_buffer TYPE tt_buffer.

    METHODS validar
      IMPORTING is_dados            TYPE zif_apont_legado_jlc=>ty_dados
      RETURNING VALUE(rt_mensagens) TYPE zif_apont_legado_jlc=>tt_mensagens.

    METHODS ler_banco
      IMPORTING iv_id           TYPE zif_apont_legado_jlc=>ty_id
      RETURNING VALUE(rs_dados) TYPE zif_apont_legado_jlc=>ty_dados.

    METHODS agora
      RETURNING VALUE(rv_ts) TYPE abp_lastchange_tstmpl.

    METHODS erro
      IMPORTING iv_numero           TYPE symsgno
                iv_v1               TYPE symsgv OPTIONAL
      RETURNING VALUE(rt_mensagens) TYPE zif_apont_legado_jlc=>tt_mensagens.
ENDCLASS.



CLASS zcl_apont_legado_jlc IMPLEMENTATION.

  METHOD get_instance.
    IF go_instance IS NOT BOUND.
      go_instance = NEW zcl_apont_legado_jlc( ).
    ENDIF.
    ro_instance = go_instance.
  ENDMETHOD.

  METHOD set_instance.
    go_instance = io_instance.
  ENDMETHOD.

  METHOD set_numerador.
    go_numerador = io_numerador.
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~get_next_id.
    " O antigo MAX + 1 colidia entre sessões: duas sessões liam o mesmo MAX
    " antes de qualquer uma gravar. O number range reserva o número de forma
    " atômica no servidor, então cada sessão recebe um número diferente.
    IF go_numerador IS NOT BOUND.
      go_numerador = NEW lcl_numerador_nr( ).
    ENDIF.
    rv_id = go_numerador->proximo( ).
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~create.
    CLEAR: et_mensagens, rv_id.

    et_mensagens = validar( is_dados ).
    IF et_mensagens IS NOT INITIAL.
      RETURN.
    ENDIF.

    DATA(ls_buffer) = CORRESPONDING ty_buffer( is_dados ).

    IF ls_buffer-apont_id IS INITIAL.
      TRY.
          ls_buffer-apont_id = zif_apont_legado_jlc~get_next_id( ).
        CATCH zcx_apont_legado_jlc INTO DATA(lx_numero).
          " Mantém o contrato de BAPI: problema vira mensagem, não exceção.
          et_mensagens = erro( iv_numero = zif_apont_legado_jlc=>gc_msg-sem_numero
                               iv_v1     = lx_numero->mv_v1 ).
          RETURN.
      ENDTRY.
    ENDIF.

    " Confere também o número recém-gerado: se o intervalo do number range
    " começar abaixo de um id já gravado, o INSERT do save daria chave duplicada.
    IF line_exists( mt_buffer[ apont_id = ls_buffer-apont_id ] )
        OR ler_banco( ls_buffer-apont_id ) IS NOT INITIAL.
      et_mensagens = erro( iv_numero = zif_apont_legado_jlc=>gc_msg-ja_existe
                           iv_v1     = |{ ls_buffer-apont_id }| ).
      RETURN.
    ENDIF.

    " Timestamp informado pelo chamador vale (variante C: o managed já carimbou
    " o etag no buffer dele e o banco tem de ficar igual). Sem ele, carimba aqui.
    IF ls_buffer-last_changed_at IS INITIAL.
      ls_buffer-last_changed_at = agora( ).
    ENDIF.
    ls_buffer-operacao = gc_operacao-criar.
    INSERT ls_buffer INTO TABLE mt_buffer.

    rv_id = ls_buffer-apont_id.
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~update.
    CLEAR et_mensagens.

    DATA(ls_atual) = zif_apont_legado_jlc~read( is_dados-apont_id ).
    IF ls_atual IS INITIAL.
      et_mensagens = erro( iv_numero = zif_apont_legado_jlc=>gc_msg-nao_existe
                           iv_v1     = |{ is_dados-apont_id }| ).
      RETURN.
    ENDIF.

    " Só o que vier marcado no controle sobrescreve o valor atual.
    IF is_controle-data_apont = abap_true.
      ls_atual-data_apont = is_dados-data_apont.
    ENDIF.
    IF is_controle-projeto = abap_true.
      ls_atual-projeto = is_dados-projeto.
    ENDIF.
    IF is_controle-descricao = abap_true.
      ls_atual-descricao = is_dados-descricao.
    ENDIF.
    IF is_controle-horas = abap_true.
      ls_atual-horas = is_dados-horas.
    ENDIF.

    et_mensagens = validar( ls_atual ).
    IF et_mensagens IS NOT INITIAL.
      RETURN.
    ENDIF.

    ls_atual-last_changed_at = COND #( WHEN is_dados-last_changed_at IS NOT INITIAL
                                       THEN is_dados-last_changed_at
                                       ELSE agora( ) ).
    DATA(ls_buffer) = CORRESPONDING ty_buffer( ls_atual ).

    " Se já está no buffer (criado ou alterado nesta LUW), mantém a operação
    " original: um registro criado e depois alterado continua sendo INSERT.
    READ TABLE mt_buffer INTO DATA(ls_existente)
      WITH TABLE KEY apont_id = ls_atual-apont_id.
    IF sy-subrc = 0.
      ls_buffer-operacao = ls_existente-operacao.
      MODIFY TABLE mt_buffer FROM ls_buffer.
    ELSE.
      ls_buffer-operacao = gc_operacao-alterar.
      INSERT ls_buffer INTO TABLE mt_buffer.
    ENDIF.
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~delete.
    CLEAR et_mensagens.

    READ TABLE mt_buffer INTO DATA(ls_buffer)
      WITH TABLE KEY apont_id = iv_id.
    IF sy-subrc = 0.
      CASE ls_buffer-operacao.
        WHEN gc_operacao-criar.
          " Nunca chegou ao banco: basta tirar do buffer.
          DELETE TABLE mt_buffer WITH TABLE KEY apont_id = iv_id.
        WHEN gc_operacao-alterar.
          ls_buffer-operacao = gc_operacao-eliminar.
          MODIFY TABLE mt_buffer FROM ls_buffer.
        WHEN OTHERS.
          et_mensagens = erro( iv_numero = zif_apont_legado_jlc=>gc_msg-ja_eliminado
                               iv_v1     = |{ iv_id }| ).
      ENDCASE.
      RETURN.
    ENDIF.

    DATA(ls_banco) = ler_banco( iv_id ).
    IF ls_banco IS INITIAL.
      et_mensagens = erro( iv_numero = zif_apont_legado_jlc=>gc_msg-nao_existe
                           iv_v1     = |{ iv_id }| ).
      RETURN.
    ENDIF.

    ls_buffer          = CORRESPONDING #( ls_banco ).
    ls_buffer-operacao = gc_operacao-eliminar.
    INSERT ls_buffer INTO TABLE mt_buffer.
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~read.
    READ TABLE mt_buffer INTO DATA(ls_buffer)
      WITH TABLE KEY apont_id = iv_id.
    IF sy-subrc = 0.
      " Eliminado no buffer conta como inexistente, mesmo ainda estando no banco.
      IF ls_buffer-operacao <> gc_operacao-eliminar.
        rs_dados = CORRESPONDING #( ls_buffer ).
      ENDIF.
      RETURN.
    ENDIF.

    rs_dados = ler_banco( iv_id ).
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~save.
    " Escrita direta na tabela: permitido aqui porque esta classe só é chamada
    " na fase de save do RAP (lsc_) ou fora do RAP. Sem COMMIT WORK.
    " Separa o buffer por operação e grava cada grupo de uma vez.
    TYPES tt_linha TYPE STANDARD TABLE OF ztapleg_jlc WITH NON-UNIQUE DEFAULT KEY.
    DATA lt_criar    TYPE tt_linha.
    DATA lt_alterar  TYPE tt_linha.
    DATA lt_eliminar TYPE tt_linha.

    LOOP AT mt_buffer INTO DATA(ls_buffer).
      DATA(ls_linha) = CORRESPONDING ztapleg_jlc( ls_buffer ).
      CASE ls_buffer-operacao.
        WHEN gc_operacao-criar.
          APPEND ls_linha TO lt_criar.
        WHEN gc_operacao-alterar.
          APPEND ls_linha TO lt_alterar.
        WHEN gc_operacao-eliminar.
          APPEND ls_linha TO lt_eliminar.
      ENDCASE.
    ENDLOOP.

    IF lt_criar IS NOT INITIAL.
      INSERT ztapleg_jlc FROM TABLE @lt_criar.
    ENDIF.
    " UPDATE/DELETE FROM TABLE não reclamam de linha inexistente: só deixam
    " sy-dbcnt menor. Se alguém apagou o registro por fora entre a leitura e o
    " save, a alteração sumiria calada. Conferir a contagem e avisar; o
    " buffer fica intacto para o chamador decidir (no RAP, dump e rollback).
    IF lt_alterar IS NOT INITIAL.
      UPDATE ztapleg_jlc FROM TABLE @lt_alterar.
      IF sy-dbcnt <> lines( lt_alterar ).
        RAISE EXCEPTION NEW zcx_apont_legado_jlc(
          textid = zcx_apont_legado_jlc=>gravacao_sem_efeito
          iv_v1  = |{ lines( lt_alterar ) - sy-dbcnt } de { lines( lt_alterar ) }| ).
      ENDIF.
    ENDIF.
    IF lt_eliminar IS NOT INITIAL.
      DELETE ztapleg_jlc FROM TABLE @lt_eliminar.
      IF sy-dbcnt <> lines( lt_eliminar ).
        RAISE EXCEPTION NEW zcx_apont_legado_jlc(
          textid = zcx_apont_legado_jlc=>gravacao_sem_efeito
          iv_v1  = |{ lines( lt_eliminar ) - sy-dbcnt } de { lines( lt_eliminar ) }| ).
      ENDIF.
    ENDIF.

    CLEAR mt_buffer.
  ENDMETHOD.

  METHOD zif_apont_legado_jlc~initialize.
    " Com number range não há mais número reservado em memória: só o buffer.
    CLEAR mt_buffer.
  ENDMETHOD.

  METHOD validar.
    IF is_dados-data_apont IS INITIAL.
      APPEND LINES OF erro( zif_apont_legado_jlc=>gc_msg-data_vazia ) TO rt_mensagens.
    ENDIF.
    IF is_dados-projeto IS INITIAL.
      APPEND LINES OF erro( zif_apont_legado_jlc=>gc_msg-projeto_vazio ) TO rt_mensagens.
    ENDIF.
    IF is_dados-horas <= 0 OR is_dados-horas > 24.
      APPEND LINES OF erro( zif_apont_legado_jlc=>gc_msg-horas_invalidas ) TO rt_mensagens.
    ENDIF.
  ENDMETHOD.

  METHOD ler_banco.
    SELECT SINGLE FROM ztapleg_jlc
      FIELDS apont_id, data_apont, projeto, descricao, horas, last_changed_at
      WHERE apont_id = @iv_id
      INTO CORRESPONDING FIELDS OF @rs_dados.
  ENDMETHOD.

  METHOD agora.
    GET TIME STAMP FIELD rv_ts.
  ENDMETHOD.

  METHOD erro.
    rt_mensagens = VALUE #( ( tipo   = zif_apont_legado_jlc=>gc_tipo_erro
                              id     = zif_apont_legado_jlc=>gc_msgid
                              numero = iv_numero
                              v1     = iv_v1 ) ).
  ENDMETHOD.

ENDCLASS.
