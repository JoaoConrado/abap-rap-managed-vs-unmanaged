*----------------------------------------------------------------------*
* Testes da variante B via EML. O BO usa o legado de verdade (singleton),
* com ZTAPLEG_JLC dublada e a fonte de números trocada por uma sequência
* fixa, porque o number range não é dublado pelo ambiente SQL.
*----------------------------------------------------------------------*
CLASS ltd_numerador DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_apont_numerador_jlc.
    DATA mv_proximo TYPE zif_apont_legado_jlc=>ty_id.
ENDCLASS.

CLASS ltd_numerador IMPLEMENTATION.
  METHOD zif_apont_numerador_jlc~proximo.
    rv_id = mv_proximo.
    mv_proximo = mv_proximo + 1.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_unmanaged DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_sql_env TYPE REF TO if_osql_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    METHODS criar_valido_grava        FOR TESTING.
    METHODS criar_rejeita_horas       FOR TESTING.
    METHODS eliminar_inexistente      FOR TESTING.
ENDCLASS.

CLASS ltc_unmanaged IMPLEMENTATION.

  METHOD class_setup.
    go_sql_env = cl_osql_test_environment=>create(
                   i_dependency_list = VALUE #( ( 'ZTAPLEG_JLC' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_sql_env->destroy( ).
    zcl_apont_legado_jlc=>set_numerador( VALUE #( ) ).
  ENDMETHOD.

  METHOD setup.
    DATA(lo_numerador) = NEW ltd_numerador( ).
    lo_numerador->mv_proximo = '0000000100'.
    zcl_apont_legado_jlc=>set_numerador( lo_numerador ).
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

  METHOD teardown.
    " ROLLBACK ENTITIES chama o cleanup do saver, que esvazia o legado.
    ROLLBACK ENTITIES.
    go_sql_env->clear_doubles( ).
  ENDMETHOD.

  METHOD criar_valido_grava.
    MODIFY ENTITIES OF zi_apont_u_jlc
      ENTITY Apontamento
        CREATE FIELDS ( DataApont Projeto Descricao Horas )
        WITH VALUE #( ( %cid      = 'B1'
                        DataApont = '20261210'
                        Projeto   = 'PROJETO TESTE'
                        Descricao = 'Teste unitário'
                        Horas     = '8.00' ) )
      MAPPED DATA(ls_mapped)
      FAILED DATA(ls_failed).

    cl_abap_unit_assert=>assert_initial( act = ls_failed-apontamento ).
    " O número vem do legado já no create (MAPPED).
    cl_abap_unit_assert=>assert_equals( act = ls_mapped-apontamento[ 1 ]-ApontId
                                        exp = '0000000100' ).

    COMMIT ENTITIES RESPONSE OF zi_apont_u_jlc
      FAILED DATA(ls_failed_save).
    cl_abap_unit_assert=>assert_initial( act = ls_failed_save-apontamento ).

    SELECT SINGLE FROM ztapleg_jlc
      FIELDS horas
      WHERE apont_id = '0000000100'
      INTO @DATA(lv_horas).
    cl_abap_unit_assert=>assert_subrc( exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = lv_horas
                                        exp = CONV ztapleg_jlc-horas( '8.00' ) ).
  ENDMETHOD.

  METHOD criar_rejeita_horas.
    " Na B a recusa vem do legado já no MODIFY (fase de interação).
    MODIFY ENTITIES OF zi_apont_u_jlc
      ENTITY Apontamento
        CREATE FIELDS ( DataApont Projeto Horas )
        WITH VALUE #( ( %cid      = 'B1'
                        DataApont = '20261210'
                        Projeto   = 'PROJETO TESTE'
                        Horas     = '25.00' ) )
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    cl_abap_unit_assert=>assert_equals( act = ls_failed-apontamento[ 1 ]-%fail-cause
                                        exp = if_abap_behv=>cause-unspecific ).
    DATA(ls_linha) = ls_reported-apontamento[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = ls_linha-%msg->if_t100_message~t100key-msgno
                                        exp = zif_apont_legado_jlc=>gc_msg-horas_invalidas ).
    cl_abap_unit_assert=>assert_equals( act = ls_linha-%element-Horas
                                        exp = if_abap_behv=>mk-on ).
  ENDMETHOD.

  METHOD eliminar_inexistente.
    " Registro que não existe: o legado diz "não existe" e a causa tem de
    " ser not_found (não unspecific).
    MODIFY ENTITIES OF zi_apont_u_jlc
      ENTITY Apontamento
        DELETE FROM VALUE #( ( ApontId = '0000000999' ) )
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    cl_abap_unit_assert=>assert_equals( act = ls_failed-apontamento[ 1 ]-%fail-cause
                                        exp = if_abap_behv=>cause-not_found ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_reported-apontamento[ 1 ]-%msg->if_t100_message~t100key-msgno
      exp = zif_apont_legado_jlc=>gc_msg-nao_existe ).
  ENDMETHOD.

ENDCLASS.
