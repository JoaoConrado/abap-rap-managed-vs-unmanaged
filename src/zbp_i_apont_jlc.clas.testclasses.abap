*----------------------------------------------------------------------*
* Testes da variante A via EML, com ZTAPONT_JLC dublada.
*----------------------------------------------------------------------*
CLASS ltc_apontamento DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_sql_env TYPE REF TO if_osql_test_environment.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS teardown.

    METHODS criar_valido_grava       FOR TESTING.
    METHODS rejeita_horas_zero       FOR TESTING.
    METHODS rejeita_horas_acima_24   FOR TESTING.
    METHODS rejeita_data_futura      FOR TESTING.

    METHODS criar
      IMPORTING iv_data          TYPE d
                iv_horas         TYPE ztapont_jlc-horas
      EXPORTING es_mapped        TYPE RESPONSE FOR MAPPED EARLY zi_apont_jlc
                es_failed        TYPE RESPONSE FOR FAILED LATE zi_apont_jlc.
ENDCLASS.

CLASS ltc_apontamento IMPLEMENTATION.

  METHOD class_setup.
    go_sql_env = cl_osql_test_environment=>create(
                   i_dependency_list = VALUE #( ( 'ZTAPONT_JLC' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_sql_env->destroy( ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
    go_sql_env->clear_doubles( ).
  ENDMETHOD.

  METHOD criar.
    MODIFY ENTITIES OF zi_apont_jlc
      ENTITY Apontamento
        CREATE FIELDS ( DataApont Projeto Descricao Horas )
        WITH VALUE #( ( %cid      = 'A1'
                        DataApont = iv_data
                        Projeto   = 'PROJETO TESTE'
                        Descricao = 'Teste unitário'
                        Horas     = iv_horas ) )
      MAPPED es_mapped.

    COMMIT ENTITIES RESPONSE OF zi_apont_jlc
      FAILED es_failed.
  ENDMETHOD.

  METHOD criar_valido_grava.
    DATA lv_ontem TYPE d.
    lv_ontem = cl_abap_context_info=>get_system_date( ) - 1.

    criar( EXPORTING iv_data   = lv_ontem
                     iv_horas  = '8.00'
           IMPORTING es_mapped = DATA(ls_mapped)
                     es_failed = DATA(ls_failed) ).

    cl_abap_unit_assert=>assert_initial( act = ls_failed-apontamento ).

    SELECT SINGLE FROM ztapont_jlc
      FIELDS horas
      WHERE apont_uuid = @ls_mapped-apontamento[ 1 ]-ApontUuid
      INTO @DATA(lv_horas).

    cl_abap_unit_assert=>assert_equals( act = lv_horas
                                        exp = CONV ztapont_jlc-horas( '8.00' ) ).
  ENDMETHOD.

  METHOD rejeita_horas_zero.
    criar( EXPORTING iv_data   = cl_abap_context_info=>get_system_date( )
                     iv_horas  = 0
           IMPORTING es_failed = DATA(ls_failed) ).

    cl_abap_unit_assert=>assert_not_initial( act = ls_failed-apontamento ).
  ENDMETHOD.

  METHOD rejeita_horas_acima_24.
    criar( EXPORTING iv_data   = cl_abap_context_info=>get_system_date( )
                     iv_horas  = '24.50'
           IMPORTING es_failed = DATA(ls_failed) ).

    cl_abap_unit_assert=>assert_not_initial( act = ls_failed-apontamento ).
  ENDMETHOD.

  METHOD rejeita_data_futura.
    DATA lv_amanha TYPE d.
    lv_amanha = cl_abap_context_info=>get_system_date( ) + 1.

    criar( EXPORTING iv_data   = lv_amanha
                     iv_horas  = '8.00'
           IMPORTING es_failed = DATA(ls_failed) ).

    cl_abap_unit_assert=>assert_not_initial( act = ls_failed-apontamento ).
  ENDMETHOD.

ENDCLASS.
