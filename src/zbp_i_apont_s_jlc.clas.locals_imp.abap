*----------------------------------------------------------------------*
* Variante C - managed with unmanaged save sobre o MESMO legado da B.
* Fase de interação: o framework faz CRUD e buffer sozinho (como na A).
* O código só entra na numeração, no lock e na validação.
* Fase de save: save_modified recebe o que mudou e repassa ao legado.
*----------------------------------------------------------------------*
CLASS lhc_apontamento DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Apontamento RESULT result.

    METHODS earlynumbering_create FOR NUMBERING
      IMPORTING entities FOR CREATE Apontamento.

    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK Apontamento.

    METHODS validarhoras FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarHoras.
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

  METHOD earlynumbering_create.
    " O número sai do legado já na criação (early). O legado guarda o último
    " número entregue, para não repetir enquanto nada foi gravado.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT entities INTO DATA(ls_entity).
      IF ls_entity-ApontId IS NOT INITIAL.
        " Chave já informada (ex.: chamada interna): só devolve.
        APPEND VALUE #( %cid    = ls_entity-%cid
                        ApontId = ls_entity-ApontId ) TO mapped-apontamento.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %cid    = ls_entity-%cid
                      ApontId = lo_legado->get_next_id( ) ) TO mapped-apontamento.
    ENDLOOP.
  ENDMETHOD.

  METHOD lock.
    " Mesmo lock da variante B: sem persistent table o managed não sabe o
    " que travar, então o BDEF declara "lock master unmanaged".
    TRY.
        DATA(lo_lock) = cl_abap_lock_object_factory=>get_instance( iv_name = 'EZAPLEG_JLC' ).
      CATCH cx_abap_lock_failure INTO DATA(lx_falha).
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

  METHOD validarhoras.
    " Validação no BO (fase de interação/save do RAP), não no legado: assim o
    " erro volta como mensagem RAP antes de chegar em save_modified.
    READ ENTITIES OF zi_apont_s_jlc IN LOCAL MODE
      ENTITY Apontamento
        FIELDS ( Horas ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_apont).

    LOOP AT lt_apont INTO DATA(ls_apont)
         WHERE Horas <= 0 OR Horas > 24.
      APPEND VALUE #( %tky = ls_apont-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky           = ls_apont-%tky
                      %msg           = new_message_with_text(
                                         severity = if_abap_behv_message=>severity-error
                                         text     = 'Horas devem ser maiores que 0 e no máximo 24' )
                      %element-Horas = if_abap_behv=>mk-on ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* Saver. Em "managed with unmanaged save" o framework já resolveu buffer,
* validações e numeração; save_modified só recebe o resultado final
* (create / update / delete) e entrega ao legado.
*----------------------------------------------------------------------*
CLASS lsc_zi_apont_s_jlc DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified    REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.
ENDCLASS.

CLASS lsc_zi_apont_s_jlc IMPLEMENTATION.

  METHOD save_modified.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT create-apontamento INTO DATA(ls_criar).
      " O id já veio da numeração early; o legado aceita id informado.
      lo_legado->create(
        EXPORTING is_dados     = VALUE #( apont_id   = ls_criar-ApontId
                                          data_apont = ls_criar-DataApont
                                          projeto    = ls_criar-Projeto
                                          descricao  = ls_criar-Descricao
                                          horas      = ls_criar-Horas
                                          " etag que o managed já devolveu ao consumidor
                                          last_changed_at = ls_criar-LastChangedAt )
        IMPORTING et_mensagens = DATA(lt_msg) ).
      IF lt_msg IS NOT INITIAL.
        APPEND VALUE #( ApontId = ls_criar-ApontId
                        %msg    = new_message_with_text(
                                    severity = if_abap_behv_message=>severity-error
                                    text     = lt_msg[ 1 ]-texto ) ) TO reported-apontamento.
      ENDIF.
    ENDLOOP.

    LOOP AT update-apontamento INTO DATA(ls_alterar).
      " Só os campos com %control ligado vieram alterados.
      lo_legado->update(
        EXPORTING is_dados     = VALUE #( apont_id   = ls_alterar-ApontId
                                          data_apont = ls_alterar-DataApont
                                          projeto    = ls_alterar-Projeto
                                          descricao  = ls_alterar-Descricao
                                          horas      = ls_alterar-Horas
                                          last_changed_at = ls_alterar-LastChangedAt )
                  is_controle  = VALUE #( data_apont = xsdbool( ls_alterar-%control-DataApont = if_abap_behv=>mk-on )
                                          projeto    = xsdbool( ls_alterar-%control-Projeto   = if_abap_behv=>mk-on )
                                          descricao  = xsdbool( ls_alterar-%control-Descricao = if_abap_behv=>mk-on )
                                          horas      = xsdbool( ls_alterar-%control-Horas     = if_abap_behv=>mk-on ) )
        IMPORTING et_mensagens = lt_msg ).
      IF lt_msg IS NOT INITIAL.
        APPEND VALUE #( ApontId = ls_alterar-ApontId
                        %msg    = new_message_with_text(
                                    severity = if_abap_behv_message=>severity-error
                                    text     = lt_msg[ 1 ]-texto ) ) TO reported-apontamento.
      ENDIF.
    ENDLOOP.

    LOOP AT delete-apontamento INTO DATA(ls_eliminar).
      lo_legado->delete( EXPORTING iv_id        = ls_eliminar-ApontId
                         IMPORTING et_mensagens = lt_msg ).
      IF lt_msg IS NOT INITIAL.
        APPEND VALUE #( ApontId = ls_eliminar-ApontId
                        %msg    = new_message_with_text(
                                    severity = if_abap_behv_message=>severity-error
                                    text     = lt_msg[ 1 ]-texto ) ) TO reported-apontamento.
      ENDIF.
    ENDLOOP.

    " Grava o buffer do legado. Sem COMMIT WORK: o RAP comita depois.
    lo_legado->save( ).
  ENDMETHOD.

  METHOD cleanup_finalize.
    " Falha antes do save: descarta números reservados e buffer do legado.
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

ENDCLASS.
