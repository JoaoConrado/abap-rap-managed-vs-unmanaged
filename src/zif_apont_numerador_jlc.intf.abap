"! Fonte de números do legado. A implementação padrão usa o objeto de
"! number range ZAPLEG_JLC; testes injetam uma sequência fixa por
"! ZCL_APONT_LEGADO_JLC=>SET_NUMERADOR, porque o intervalo de número não é
"! dublado pelo cl_osql_test_environment.
INTERFACE zif_apont_numerador_jlc PUBLIC.

  METHODS proximo
    RETURNING VALUE(rv_id) TYPE zif_apont_legado_jlc=>ty_id
    RAISING   zcx_apont_legado_jlc.

ENDINTERFACE.
