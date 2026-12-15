*----------------------------------------------------------------------*
* Testes da variante C via EML. O BO grava pelo legado de verdade
* (singleton) em save_modified, com ZTAPLEG_JLC dublada e a fonte de
* números trocada por uma sequência fixa, porque o number range não é
* dublado pelo ambiente SQL.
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

CLASS ltc_unmanaged_save DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_sql_env TYPE REF TO if_osql_test_environment.

    DATA mo_numerador TYPE REF TO ltd_numerador.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    METHODS criar_valido_grava       FOR TESTING.
    METHODS rejeita_projeto_vazio    FOR TESTING.
    METHODS rejeita_id_existente     FOR TESTING.

    METHODS criar
      IMPORTING iv_projeto  TYPE ztapleg_jlc-projeto
      EXPORTING es_mapped   TYPE RESPONSE FOR MAPPED EARLY zi_apont_s_jlc
                es_failed   TYPE RESPONSE FOR FAILED LATE zi_apont_s_jlc
                es_reported TYPE RESPONSE FOR REPORTED LATE zi_apont_s_jlc.
ENDCLASS.

CLASS ltc_unmanaged_save IMPLEMENTATION.

  METHOD class_setup.
    go_sql_env = cl_osql_test_environment=>create(
                   i_dependency_list = VALUE #( ( 'ZTAPLEG_JLC' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_sql_env->destroy( ).
    zcl_apont_legado_jlc=>set_numerador( VALUE #( ) ).
  ENDMETHOD.

  METHOD setup.
    " Um registro já gravado com id 5, para o teste de id repetido.
    DATA lt_banco TYPE STANDARD TABLE OF ztapleg_jlc WITH NON-UNIQUE DEFAULT KEY.
    lt_banco = VALUE #( ( apont_id   = '0000000005'
                          data_apont = '20261201'
                          projeto    = 'PROJETO BANCO'
                          horas      = '4.00' ) ).
    go_sql_env->insert_test_data( lt_banco ).

    mo_numerador = NEW #( ).
    mo_numerador->mv_proximo = '0000000200'.
    zcl_apont_legado_jlc=>set_numerador( mo_numerador ).
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
  ENDMETHOD.

  METHOD teardown.
    ROLLBACK ENTITIES.
    zcl_apont_legado_jlc=>get_instance( )->initialize( ).
    go_sql_env->clear_doubles( ).
  ENDMETHOD.

  METHOD criar.
    MODIFY ENTITIES OF zi_apont_s_jlc
      ENTITY Apontamento
        CREATE FIELDS ( DataApont Projeto Descricao Horas )
        WITH VALUE #( ( %cid      = 'C1'
                        DataApont = '20261210'
                        Projeto   = iv_projeto
                        Descricao = 'Teste unitário'
                        Horas     = '8.00' ) )
      MAPPED es_mapped.

    " Na C as regras do legado são validações on save: a recusa aparece no
    " COMMIT, antes de save_modified.
    COMMIT ENTITIES RESPONSE OF zi_apont_s_jlc
      FAILED   es_failed
      REPORTED es_reported.
  ENDMETHOD.

  METHOD criar_valido_grava.
    criar( EXPORTING iv_projeto  = 'PROJETO TESTE'
           IMPORTING es_mapped   = DATA(ls_mapped)
                     es_failed   = DATA(ls_failed) ).

    cl_abap_unit_assert=>assert_initial( act = ls_failed-apontamento ).
    " Early numbering: o número sai na hora do MODIFY.
    cl_abap_unit_assert=>assert_equals( act = ls_mapped-apontamento[ 1 ]-ApontId
                                        exp = '0000000200' ).

    SELECT SINGLE FROM ztapleg_jlc
      FIELDS projeto
      WHERE apont_id = '0000000200'
      INTO @DATA(lv_projeto).
    cl_abap_unit_assert=>assert_subrc( exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = lv_projeto exp = 'PROJETO TESTE' ).
  ENDMETHOD.

  METHOD rejeita_projeto_vazio.
    criar( EXPORTING iv_projeto  = ''
           IMPORTING es_failed   = DATA(ls_failed)
                     es_reported = DATA(ls_reported) ).

    cl_abap_unit_assert=>assert_not_initial( act = ls_failed-apontamento ).
    DATA(ls_linha) = ls_reported-apontamento[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = ls_linha-%msg->if_t100_message~t100key-msgno
                                        exp = zif_apont_legado_jlc=>gc_msg-projeto_vazio ).
    cl_abap_unit_assert=>assert_equals( act = ls_linha-%element-Projeto
                                        exp = if_abap_behv=>mk-on ).

    " Recusado antes do save: nada chegou ao banco.
    SELECT COUNT(*) FROM ztapleg_jlc INTO @DATA(lv_qtd).
    cl_abap_unit_assert=>assert_equals( act = lv_qtd exp = 1 ).
  ENDMETHOD.

  METHOD rejeita_id_existente.
    " Intervalo do number range "atrás" do banco: entrega o 5, que já existe.
    mo_numerador->mv_proximo = '0000000005'.

    criar( EXPORTING iv_projeto  = 'PROJETO TESTE'
           IMPORTING es_failed   = DATA(ls_failed)
                     es_reported = DATA(ls_reported) ).

    cl_abap_unit_assert=>assert_not_initial( act = ls_failed-apontamento ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_reported-apontamento[ 1 ]-%msg->if_t100_message~t100key-msgno
      exp = zif_apont_legado_jlc=>gc_msg-ja_existe ).

    " O registro 5 continua o original.
    SELECT SINGLE FROM ztapleg_jlc
      FIELDS projeto
      WHERE apont_id = '0000000005'
      INTO @DATA(lv_projeto).
    cl_abap_unit_assert=>assert_equals( act = lv_projeto exp = 'PROJETO BANCO' ).
  ENDMETHOD.

ENDCLASS.
