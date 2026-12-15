*----------------------------------------------------------------------*
* Testes da classe legado com a tabela ZTAPLEG_JLC dublada
* (cl_osql_test_environment). SELECT e DML vão para o dublê.
* O number range não é dublado pelo ambiente SQL: a fonte de números é
* trocada por uma sequência fixa (set_numerador).
*----------------------------------------------------------------------*
CLASS ltd_numerador DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_apont_numerador_jlc.
    "! Próximo número que o dublê vai entregar.
    DATA mv_proximo TYPE zif_apont_legado_jlc=>ty_id.
ENDCLASS.

CLASS ltd_numerador IMPLEMENTATION.
  METHOD zif_apont_numerador_jlc~proximo.
    rv_id = mv_proximo.
    mv_proximo = mv_proximo + 1.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_legado DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CLASS-DATA go_sql_env TYPE REF TO if_osql_test_environment.

    DATA mo_cut       TYPE REF TO zif_apont_legado_jlc.
    DATA mo_numerador TYPE REF TO ltd_numerador.

    CLASS-METHODS class_setup.
    CLASS-METHODS class_teardown.
    METHODS setup.
    METHODS teardown.

    METHODS next_id_usa_numerador       FOR TESTING RAISING cx_static_check.
    METHODS create_usa_numero_gerado    FOR TESTING.
    METHODS create_rejeita_numero_usado FOR TESTING.
    METHODS create_e_save_grava         FOR TESTING RAISING cx_static_check.
    METHODS create_rejeita_horas        FOR TESTING.
    METHODS update_respeita_controle    FOR TESTING.
    METHODS update_id_inexistente       FOR TESTING.
    METHODS delete_de_criado_nao_grava  FOR TESTING RAISING cx_static_check.
    METHODS read_ve_buffer_antes_banco  FOR TESTING.
    METHODS save_sem_linha_sinaliza     FOR TESTING.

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
    " Volta ao number range para não vazar o dublê para outra classe de teste.
    zcl_apont_legado_jlc=>set_numerador( VALUE #( ) ).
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

    " Números previsíveis a partir de 6.
    mo_numerador = NEW #( ).
    mo_numerador->mv_proximo = '0000000006'.
    zcl_apont_legado_jlc=>set_numerador( mo_numerador ).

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

  METHOD next_id_usa_numerador.
    cl_abap_unit_assert=>assert_equals( act = mo_cut->get_next_id( )
                                        exp = '0000000006' ).
    cl_abap_unit_assert=>assert_equals( act = mo_cut->get_next_id( )
                                        exp = '0000000007' ).
  ENDMETHOD.

  METHOD create_usa_numero_gerado.
    cl_abap_unit_assert=>assert_equals( act = mo_cut->create( dados_validos( ) )
                                        exp = '0000000006' ).
  ENDMETHOD.

  METHOD create_rejeita_numero_usado.
    " Intervalo do number range abaixo de um id já gravado: o create recusa
    " em vez de deixar o INSERT do save estourar por chave duplicada.
    mo_numerador->mv_proximo = '0000000005'.

    mo_cut->create( EXPORTING is_dados     = dados_validos( )
                    IMPORTING et_mensagens = DATA(lt_msg)
                    RECEIVING rv_id        = DATA(lv_id) ).

    cl_abap_unit_assert=>assert_initial( act = lv_id ).
    cl_abap_unit_assert=>assert_equals( act = lt_msg[ 1 ]-numero
                                        exp = zif_apont_legado_jlc=>gc_msg-ja_existe ).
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

    cl_abap_unit_assert=>assert_initial( act = lv_id ).
    cl_abap_unit_assert=>assert_equals( act = lt_msg[ 1 ]-id
                                        exp = zif_apont_legado_jlc=>gc_msgid ).
    cl_abap_unit_assert=>assert_equals( act = lt_msg[ 1 ]-numero
                                        exp = zif_apont_legado_jlc=>gc_msg-horas_invalidas ).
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
    cl_abap_unit_assert=>assert_equals( act = lt_msg[ 1 ]-numero
                                        exp = zif_apont_legado_jlc=>gc_msg-nao_existe ).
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

  METHOD save_sem_linha_sinaliza.
    " Alteração no buffer, mas o registro some do banco antes do save
    " (alguém apagou por fora). O UPDATE não acha a linha: tem de avisar.
    mo_cut->update( is_dados    = VALUE #( apont_id = '0000000005' horas = '2.00' )
                    is_controle = VALUE #( horas = abap_true ) ).
    DELETE FROM ztapleg_jlc WHERE apont_id = '0000000005'.

    TRY.
        mo_cut->save( ).
        cl_abap_unit_assert=>fail( msg = 'save deveria sinalizar a linha que não existe mais' ).
      CATCH zcx_apont_legado_jlc INTO DATA(lx_erro).
        cl_abap_unit_assert=>assert_equals(
          act = lx_erro->if_t100_message~t100key-msgno
          exp = zcx_apont_legado_jlc=>gravacao_sem_efeito-msgno ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
