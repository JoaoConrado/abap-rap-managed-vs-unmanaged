*----------------------------------------------------------------------*
* Variante A - managed. O framework faz CRUD, buffer, lock, etag e grava
* em ZTAPONT_JLC. Aqui só existe regra de negócio: autorização e validações.
*----------------------------------------------------------------------*
CLASS lhc_apontamento DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Apontamento RESULT result.

    METHODS validarhoras FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarHoras.

    METHODS validardata FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarData.
ENDCLASS.

CLASS lhc_apontamento IMPLEMENTATION.

  METHOD get_global_authorizations.
    " Ponto para o AUTHORITY-CHECK de um objeto de autorização; liberado no estudo.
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

  METHOD validarhoras.
    READ ENTITIES OF zi_apont_jlc IN LOCAL MODE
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

  METHOD validardata.
    " ABAP Cloud: data do sistema vem de cl_abap_context_info, não de sy-datum.
    DATA(lv_hoje) = cl_abap_context_info=>get_system_date( ).

    READ ENTITIES OF zi_apont_jlc IN LOCAL MODE
      ENTITY Apontamento
        FIELDS ( DataApont ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_apont).

    LOOP AT lt_apont INTO DATA(ls_apont)
         WHERE DataApont IS INITIAL OR DataApont > lv_hoje.
      APPEND VALUE #( %tky = ls_apont-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky               = ls_apont-%tky
                      %msg               = new_message_with_text(
                                             severity = if_abap_behv_message=>severity-error
                                             text     = 'Data do apontamento não pode ser futura' )
                      %element-DataApont = if_abap_behv=>mk-on ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
