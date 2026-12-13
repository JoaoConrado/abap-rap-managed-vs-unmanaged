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

    "! Junta as mensagens do legado num texto só, para o REPORTED.
    METHODS texto_mensagens
      IMPORTING it_mensagens    TYPE zif_apont_legado_jlc=>tt_mensagens
      RETURNING VALUE(rv_texto) TYPE string.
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
      ELSE.
        APPEND VALUE #( %cid        = ls_entity-%cid
                        %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-apontamento.
        APPEND VALUE #( %cid = ls_entity-%cid
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = texto_mensagens( lt_msg ) ) ) TO reported-apontamento.
      ENDIF.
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

      IF lt_msg IS NOT INITIAL.
        APPEND VALUE #( %tky        = ls_entity-%tky
                        %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-apontamento.
        APPEND VALUE #( %tky = ls_entity-%tky
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = texto_mensagens( lt_msg ) ) ) TO reported-apontamento.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD delete.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT keys INTO DATA(ls_key).
      lo_legado->delete( EXPORTING iv_id        = ls_key-ApontId
                         IMPORTING et_mensagens = DATA(lt_msg) ).

      IF lt_msg IS NOT INITIAL.
        APPEND VALUE #( %tky        = ls_key-%tky
                        %fail-cause = if_abap_behv=>cause-not_found ) TO failed-apontamento.
        APPEND VALUE #( %tky = ls_key-%tky
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = texto_mensagens( lt_msg ) ) ) TO reported-apontamento.
      ENDIF.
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
                          %msg = new_message_with_text(
                                   severity = if_abap_behv_message=>severity-error
                                   text     = 'Apontamento bloqueado por outro usuário' ) ) TO reported-apontamento.
        CATCH cx_abap_lock_failure INTO lx_falha.
          RAISE SHORTDUMP lx_falha.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD texto_mensagens.
    rv_texto = concat_lines_of( table = VALUE string_table( FOR ls_msg IN it_mensagens ( ls_msg-texto ) )
                                sep   = `; ` ).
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
    zcl_apont_legado_jlc=>get_instance( )->save( ).
  ENDMETHOD.

  METHOD cleanup.
    " Depois do save (com sucesso): esvazia o buffer do legado.
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

  METHOD cleanup_finalize.
    " Falha em finalize/check_before_save: descarta o que estava pendente.
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

ENDCLASS.
