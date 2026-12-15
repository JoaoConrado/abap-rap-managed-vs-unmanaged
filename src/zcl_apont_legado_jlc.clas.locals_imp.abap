*----------------------------------------------------------------------*
* Fonte de números padrão: objeto de number range ZAPLEG_JLC, intervalo 01.
* cl_numberrange_runtime é a API liberada no ABAP Cloud (NUMBER_GET não é).
*----------------------------------------------------------------------*
CLASS lcl_numerador_nr DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_apont_numerador_jlc.

  PRIVATE SECTION.
    CONSTANTS gc_objeto    TYPE c LENGTH 10 VALUE 'ZAPLEG_JLC'.
    CONSTANTS gc_intervalo TYPE c LENGTH 2  VALUE '01'.
ENDCLASS.

CLASS lcl_numerador_nr IMPLEMENTATION.

  METHOD zif_apont_numerador_jlc~proximo.
    TRY.
        cl_numberrange_runtime=>number_get(
          EXPORTING nr_range_nr = gc_intervalo
                    object      = gc_objeto
          IMPORTING number      = DATA(lv_numero) ).
      CATCH cx_number_ranges INTO DATA(lx_nr).
        " Objeto ou intervalo não mantido, intervalo esgotado etc.
        RAISE EXCEPTION NEW zcx_apont_legado_jlc(
          textid   = zcx_apont_legado_jlc=>numero_indisponivel
          previous = lx_nr
          iv_v1    = CONV #( lx_nr->get_text( ) ) ).
    ENDTRY.

    " number vem como texto de 20 posições com zeros à esquerda; a conversão
    " para NUMC 10 fica com os 10 dígitos da direita.
    rv_id = lv_numero.
  ENDMETHOD.

ENDCLASS.
