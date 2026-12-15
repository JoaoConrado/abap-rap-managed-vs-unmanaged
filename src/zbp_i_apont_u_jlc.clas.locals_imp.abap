*----------------------------------------------------------------------*
* Variante B - unmanaged sobre o legado ZCL_APONT_LEGADO_JLC.
* Fase de interação (lhc_): cada operação vira chamada ao legado, que
* guarda as mudanças no buffer dele. Nada é gravado aqui.
* Fase de save (lsc_): o saver manda o legado gravar o buffer.
*----------------------------------------------------------------------*
CLASS lhc_apontamento DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Apontamento RESULT result.

    METHODS create FOR MODIFY
      IMPORTING entities FOR CREATE Apontamento.

    METHODS update FOR MODIFY
      IMPORTING entities FOR UPDATE Apontamento.

    METHODS delete FOR MODIFY
      IMPORTING keys FOR DELETE Apontamento.

    METHODS read FOR READ
      IMPORTING keys FOR READ Apontamento RESULT result.

    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK Apontamento.

    "! Mensagem T100 do legado convertida para o REPORTED.
    METHODS mensagem
      IMPORTING is_msg        TYPE zif_apont_legado_jlc=>ty_mensagem
      RETURNING VALUE(ro_msg) TYPE REF TO if_abap_behv_message.

    "! O legado disse que o registro não existe (ou já foi eliminado)?
    "! Decide entre cause-not_found e cause-unspecific no FAILED.
    METHODS nao_encontrado
      IMPORTING it_mensagens    TYPE zif_apont_legado_jlc=>tt_mensagens
      RETURNING VALUE(rv_achou) TYPE abap_bool.
ENDCLASS.

CLASS lhc_apontamento IMPLEMENTATION.

  METHOD get_global_authorizations.
    IF requested_authorizations-%create = if_abap_behv=>mk-on.
      result-%create = if_abap_behv=>auth-allowed.
    ENDIF.
    IF requested_authorizations-%update = if_abap_behv=>mk-on.
      result-%update = if_abap_behv=>auth-allowed.
    ENDIF.
    IF requested_authorizations-%delete = if_abap_behv=>mk-on.
      result-%delete = if_abap_behv=>auth-allowed.
    ENDIF.
  ENDMETHOD.

  METHOD create.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT entities INTO DATA(ls_entity).
      " Numeração early feita pelo próprio legado (create sem id gera o número).
      lo_legado->create(
        EXPORTING is_dados     = VALUE #( data_apont = ls_entity-DataApont
                                          projeto    = ls_entity-Projeto
                                          descricao  = ls_entity-Descricao
                                          horas      = ls_entity-Horas )
        IMPORTING et_mensagens = DATA(lt_msg)
        RECEIVING rv_id        = DATA(lv_id) ).

      IF lt_msg IS INITIAL.
        " MAPPED liga o %cid do consumidor à chave definitiva.
        APPEND VALUE #( %cid    = ls_entity-%cid
                        ApontId = lv_id ) TO mapped-apontamento.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %cid        = ls_entity-%cid
                      %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-apontamento.
      " Uma linha de REPORTED por mensagem do legado, marcando o campo.
      LOOP AT lt_msg INTO DATA(ls_msg).
        APPEND VALUE #( %cid               = ls_entity-%cid
                        %msg               = mensagem( ls_msg )
                        %element-DataApont = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-data_vazia
                                                     THEN if_abap_behv=>mk-on )
                        %element-Projeto   = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-projeto_vazio
                                                     THEN if_abap_behv=>mk-on )
                        %element-Horas     = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-horas_invalidas
                                                     THEN if_abap_behv=>mk-on ) ) TO reported-apontamento.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD update.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT entities INTO DATA(ls_entity).
      " %control diz quais campos o consumidor mandou: vira a estrutura ...X do legado.
      lo_legado->update(
        EXPORTING is_dados     = VALUE #( apont_id   = ls_entity-ApontId
                                          data_apont = ls_entity-DataApont
                                          projeto    = ls_entity-Projeto
                                          descricao  = ls_entity-Descricao
                                          horas      = ls_entity-Horas )
                  is_controle  = VALUE #( data_apont = xsdbool( ls_entity-%control-DataApont = if_abap_behv=>mk-on )
                                          projeto    = xsdbool( ls_entity-%control-Projeto   = if_abap_behv=>mk-on )
                                          descricao  = xsdbool( ls_entity-%control-Descricao = if_abap_behv=>mk-on )
                                          horas      = xsdbool( ls_entity-%control-Horas     = if_abap_behv=>mk-on ) )
        IMPORTING et_mensagens = DATA(lt_msg) ).

      IF lt_msg IS INITIAL.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky        = ls_entity-%tky
                      %fail-cause = COND #( WHEN nao_encontrado( lt_msg )
                                            THEN if_abap_behv=>cause-not_found
                                            ELSE if_abap_behv=>cause-unspecific ) ) TO failed-apontamento.
      LOOP AT lt_msg INTO DATA(ls_msg).
        APPEND VALUE #( %tky               = ls_entity-%tky
                        %msg               = mensagem( ls_msg )
                        %element-DataApont = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-data_vazia
                                                     THEN if_abap_behv=>mk-on )
                        %element-Projeto   = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-projeto_vazio
                                                     THEN if_abap_behv=>mk-on )
                        %element-Horas     = COND #( WHEN ls_msg-numero = zif_apont_legado_jlc=>gc_msg-horas_invalidas
                                                     THEN if_abap_behv=>mk-on ) ) TO reported-apontamento.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD delete.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT keys INTO DATA(ls_key).
      lo_legado->delete( EXPORTING iv_id        = ls_key-ApontId
                         IMPORTING et_mensagens = DATA(lt_msg) ).

      IF lt_msg IS INITIAL.
        CONTINUE.
      ENDIF.

      " A causa segue o que o legado disse: inexistente/já eliminado é
      " not_found; qualquer outra recusa fica unspecific.
      APPEND VALUE #( %tky        = ls_key-%tky
                      %fail-cause = COND #( WHEN nao_encontrado( lt_msg )
                                            THEN if_abap_behv=>cause-not_found
                                            ELSE if_abap_behv=>cause-unspecific ) ) TO failed-apontamento.
      LOOP AT lt_msg INTO DATA(ls_msg).
        APPEND VALUE #( %tky = ls_key-%tky
                        %msg = mensagem( ls_msg ) ) TO reported-apontamento.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD read.
    " Lê pelo legado (buffer primeiro, depois banco): assim o framework vê as
    " mudanças ainda não gravadas, inclusive para conferir o etag.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT keys INTO DATA(ls_key).
      DATA(ls_dados) = lo_legado->read( ls_key-ApontId ).
      IF ls_dados IS INITIAL.
        APPEND VALUE #( %tky        = ls_key-%tky
                        %fail-cause = if_abap_behv=>cause-not_found ) TO failed-apontamento.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky          = ls_key-%tky
                      DataApont     = ls_dados-data_apont
                      Projeto       = ls_dados-projeto
                      Descricao     = ls_dados-descricao
                      Horas         = ls_dados-horas
                      LastChangedAt = ls_dados-last_changed_at ) TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD lock.
    " Em unmanaged o lock é nosso. Objeto de lock EZAPLEG_JLC (ENQU) acessado
    " pela API liberada cl_abap_lock_object_factory. O lock é liberado pelo
    " framework no fim da LUW (commit ou rollback).
    TRY.
        DATA(lo_lock) = cl_abap_lock_object_factory=>get_instance( iv_name = 'EZAPLEG_JLC' ).
      CATCH cx_abap_lock_failure INTO DATA(lx_falha).
        " Objeto de lock inexistente/inativo: erro de instalação, não de negócio.
        RAISE SHORTDUMP lx_falha.
    ENDTRY.

    LOOP AT keys INTO DATA(ls_key).
      TRY.
          lo_lock->enqueue(
            it_parameter = VALUE #( ( name  = 'APONT_ID'
                                      value = REF #( ls_key-ApontId ) ) ) ).
        CATCH cx_abap_foreign_lock.
          APPEND VALUE #( %tky        = ls_key-%tky
                          %fail-cause = if_abap_behv=>cause-locked ) TO failed-apontamento.
          APPEND VALUE #( %tky = ls_key-%tky
                          %msg = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                              number   = zif_apont_legado_jlc=>gc_msg-bloqueado
                                              severity = if_abap_behv_message=>severity-error ) ) TO reported-apontamento.
        CATCH cx_abap_lock_failure INTO lx_falha.
          RAISE SHORTDUMP lx_falha.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD mensagem.
    ro_msg = new_message( id       = is_msg-id
                          number   = is_msg-numero
                          severity = if_abap_behv_message=>severity-error
                          v1       = is_msg-v1 ).
  ENDMETHOD.

  METHOD nao_encontrado.
    rv_achou = xsdbool( line_exists( it_mensagens[ numero = zif_apont_legado_jlc=>gc_msg-nao_existe ] )
                     OR line_exists( it_mensagens[ numero = zif_apont_legado_jlc=>gc_msg-ja_eliminado ] ) ).
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* Saver. Em unmanaged com CRUD o padrão SAP é ter a lsc_ completa:
* o framework chama finalize -> check_before_save -> save -> cleanup
* (ou cleanup_finalize se algo falhar antes do save).
*----------------------------------------------------------------------*
CLASS lsc_zi_apont_u_jlc DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS finalize          REDEFINITION.
    METHODS check_before_save REDEFINITION.
    METHODS save              REDEFINITION.
    METHODS cleanup           REDEFINITION.
    METHODS cleanup_finalize  REDEFINITION.
ENDCLASS.

CLASS lsc_zi_apont_u_jlc IMPLEMENTATION.

  METHOD finalize.
    " Último ponto para ajustar dados no buffer antes de gravar. Nada a fazer:
    " o legado já valida e carimba LAST_CHANGED_AT no create/update.
  ENDMETHOD.

  METHOD check_before_save.
    " Consistência final antes do ponto sem volta. Validações já ocorreram
    " no legado durante a interação.
  ENDMETHOD.

  METHOD save.
    " Único lugar onde o banco é tocado. Sem COMMIT WORK: quem comita é o RAP.
    " A fase de save não pode falhar (não há FAILED aqui): se o legado não
    " conseguir gravar tudo, por exemplo porque alguém apagou o registro por
    " fora, o único jeito seguro é derrubar a LUW. O dump desfaz o que já
    " tinha sido escrito e nada é comitado pela metade.
    TRY.
        zcl_apont_legado_jlc=>get_instance( )->save( ).
      CATCH zcx_apont_legado_jlc INTO DATA(lx_erro).
        RAISE SHORTDUMP lx_erro.
    ENDTRY.
  ENDMETHOD.

  METHOD cleanup.
    " Chamado depois do save e também no ROLLBACK ENTITIES: é aqui que o
    " buffer do legado é descartado.
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

  METHOD cleanup_finalize.
    " Chamado quando finalize ou check_before_save recusam o save. A transação
    " RAP continua viva (o consumidor pode corrigir e salvar de novo), então o
    " buffer do legado tem de continuar lá. Só se desfaz o que o finalize
    " alterou, e o finalize desta variante não altera nada.
  ENDMETHOD.

ENDCLASS.
