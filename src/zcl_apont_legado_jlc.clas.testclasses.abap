*----------------------------------------------------------------------*
* Testes da classe legado com a tabela ZTAPLEG_JLC dublada
* (cl_osql_test_environment). SELECT e DML vão para o dublê.
*----------------------------------------------------------------------*
CLASS ltc_legado DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_sql_env TYPE REF TO if_osql_test_environment.

    DATA mo_cut TYPE REF TO zif_apont_legado_jlc.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    METHODS next_id_considera_banco     FOR TESTING.
    METHODS next_id_considera_buffer    FOR TESTING.
    METHODS create_e_save_grava         FOR TESTING.
    METHODS create_rejeita_horas        FOR TESTING.
    METHODS update_respeita_controle    FOR TESTING.
    METHODS update_id_inexistente       FOR TESTING.
    METHODS delete_de_criado_nao_grava  FOR TESTING.
    METHODS read_ve_buffer_antes_banco  FOR TESTING.

    METHODS dados_validos
      RETURNING VALUE(rs_dados) TYPE zif_apont_legado_jlc=>ty_dados.
ENDCLASS.

CLASS ltc_legado IMPLEMENTATION.

  METHOD class_setup.
    go_sql_env = cl_osql_test_environment=>create(
                   i_dependency_list = VALUE #( ( 'ZTAPLEG_JLC' ) ) ).
  ENDMETHOD.

  METHOD class_teardown.
    go_sql_env->destroy( ).
  ENDMETHOD.

  METHOD setup.
    " Um registro já "gravado" no banco, com id 5.
    DATA lt_banco TYPE STANDARD TABLE OF ztapleg_jlc WITH NON-UNIQUE DEFAULT KEY.
    lt_banco = VALUE #( ( apont_id   = '0000000005'
                          data_apont = '20261201'
                          projeto    = 'PROJETO BANCO'
                          descricao  = 'Registro pré-existente'
                          horas      = '4.00' ) ).
    go_sql_env->insert_test_data( lt_banco ).

    " Singleton: zera o buffer para cada teste partir do mesmo estado.
    mo_cut = zcl_apont_legado_jlc=>get_instance( ).
    mo_cut->initialize( ).
  ENDMETHOD.

  METHOD teardown.
    mo_cut->initialize( ).
    go_sql_env->clear_doubles( ).
  ENDMETHOD.

  METHOD dados_validos.
    rs_dados = VALUE #( data_apont = '20261210'
                        projeto    = 'PROJETO TESTE'
                        descricao  = 'Teste unitário'
                        horas      = '8.00' ).
  ENDMETHOD.

  METHOD next_id_considera_banco.
    cl_abap_unit_assert=>assert_equals( act = mo_cut->get_next_id( )
                                        exp = '0000000006' ).
  ENDMETHOD.

  METHOD next_id_considera_buffer.
    " O create pega o 6 e o deixa no buffer; o próximo tem de ser 7.
    mo_cut->create( dados_validos( ) ).
    cl_abap_unit_assert=>assert_equals( act = mo_cut->get_next_id( )
                                        exp = '0000000007' ).
  ENDMETHOD.

  METHOD create_e_save_grava.
    mo_cut->create( EXPORTING is_dados     = dados_validos( )
                    IMPORTING et_mensagens = DATA(lt_msg)
                    RECEIVING rv_id        = DATA(lv_id) ).
    cl_abap_unit_assert=>assert_initial( act = lt_msg ).

    " Antes do save, nada no banco.
    SELECT SINGLE FROM ztapleg_jlc FIELDS apont_id
      WHERE apont_id = @lv_id INTO @DATA(lv_antes) ##NEEDED.
    cl_abap_unit_assert=>assert_subrc( exp = 4 ).

    mo_cut->save( ).

    SELECT SINGLE FROM ztapleg_jlc FIELDS horas
      WHERE apont_id = @lv_id INTO @DATA(lv_horas).
    cl_abap_unit_assert=>assert_subrc( exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = lv_horas exp = CONV ztapleg_jlc-horas( '8.00' ) ).
  ENDMETHOD.

  METHOD create_rejeita_horas.
    DATA(ls_dados) = dados_validos( ).
    ls_dados-horas = '25.00'.

    mo_cut->create( EXPORTING is_dados     = ls_dados
                    IMPORTING et_mensagens = DATA(lt_msg)
                    RECEIVING rv_id        = DATA(lv_id) ).

    cl_abap_unit_assert=>assert_not_initial( act = lt_msg ).
    cl_abap_unit_assert=>assert_initial( act = lv_id ).
  ENDMETHOD.

  METHOD update_respeita_controle.
    " Muda horas e descrição, mas só marca horas no controle.
    DATA(ls_dados) = VALUE zif_apont_legado_jlc=>ty_dados( apont_id  = '0000000005'
                                                           descricao = 'NÃO DEVE GRAVAR'
                                                           horas     = '6.50' ).
    mo_cut->update( EXPORTING is_dados     = ls_dados
                              is_controle  = VALUE #( horas = abap_true )
                    IMPORTING et_mensagens = DATA(lt_msg) ).
    cl_abap_unit_assert=>assert_initial( act = lt_msg ).

    DATA(ls_lido) = mo_cut->read( '0000000005' ).
    cl_abap_unit_assert=>assert_equals( act = ls_lido-horas     exp = CONV ztapleg_jlc-horas( '6.50' ) ).
    cl_abap_unit_assert=>assert_equals( act = ls_lido-descricao exp = 'Registro pré-existente' ).
  ENDMETHOD.

  METHOD update_id_inexistente.
    mo_cut->update( EXPORTING is_dados     = VALUE #( apont_id = '0000000999' horas = '1.00' )
                              is_controle  = VALUE #( horas = abap_true )
                    IMPORTING et_mensagens = DATA(lt_msg) ).
    cl_abap_unit_assert=>assert_not_initial( act = lt_msg ).
  ENDMETHOD.

  METHOD delete_de_criado_nao_grava.
    " Criado e eliminado na mesma LUW: o save não deve tocar no banco.
    DATA(lv_id) = mo_cut->create( dados_validos( ) ).
    mo_cut->delete( lv_id ).
    mo_cut->save( ).

    SELECT COUNT(*) FROM ztapleg_jlc INTO @DATA(lv_qtd).
    cl_abap_unit_assert=>assert_equals( act = lv_qtd exp = 1 ).
  ENDMETHOD.

  METHOD read_ve_buffer_antes_banco.
    " Eliminado no buffer, mas ainda no banco: read tem de dizer "não existe".
    mo_cut->delete( '0000000005' ).
    cl_abap_unit_assert=>assert_initial( act = mo_cut->read( '0000000005' ) ).
  ENDMETHOD.

ENDCLASS.
