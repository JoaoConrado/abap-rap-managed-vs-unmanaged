"! Erro técnico do legado que não cabe numa mensagem de negócio: número que
"! não pôde ser gerado ou gravação que não afetou o banco. Os textos vêm da
"! classe de mensagem ZAPONT_JLC.
CLASS zcx_apont_legado_jlc DEFINITION
  PUBLIC
  INHERITING FROM cx_static_check
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_t100_message.

    CONSTANTS:
      BEGIN OF numero_indisponivel,
        msgid TYPE symsgid VALUE 'ZAPONT_JLC',
        msgno TYPE symsgno VALUE '009',
        attr1 TYPE scx_attrname VALUE 'MV_V1',
        attr2 TYPE scx_attrname VALUE '',
        attr3 TYPE scx_attrname VALUE '',
        attr4 TYPE scx_attrname VALUE '',
      END OF numero_indisponivel.

    CONSTANTS:
      BEGIN OF gravacao_sem_efeito,
        msgid TYPE symsgid VALUE 'ZAPONT_JLC',
        msgno TYPE symsgno VALUE '010',
        attr1 TYPE scx_attrname VALUE 'MV_V1',
        attr2 TYPE scx_attrname VALUE '',
        attr3 TYPE scx_attrname VALUE '',
        attr4 TYPE scx_attrname VALUE '',
      END OF gravacao_sem_efeito.

    CONSTANTS:
      BEGIN OF recusado_no_save,
        msgid TYPE symsgid VALUE 'ZAPONT_JLC',
        msgno TYPE symsgno VALUE '011',
        attr1 TYPE scx_attrname VALUE 'MV_V1',
        attr2 TYPE scx_attrname VALUE '',
        attr3 TYPE scx_attrname VALUE '',
        attr4 TYPE scx_attrname VALUE '',
      END OF recusado_no_save.

    "! Variável &1 do texto (id do apontamento ou detalhe do erro).
    DATA mv_v1 TYPE symsgv READ-ONLY.

    METHODS constructor
      IMPORTING textid   LIKE if_t100_message=>t100key OPTIONAL
                previous LIKE previous OPTIONAL
                iv_v1    TYPE symsgv OPTIONAL.
ENDCLASS.



CLASS zcx_apont_legado_jlc IMPLEMENTATION.

  METHOD constructor ##ADT_SUPPRESS_GENERATION.
    super->constructor( previous = previous ).
    mv_v1 = iv_v1.
    if_t100_message~t100key = COND #( WHEN textid IS INITIAL
                                      THEN numero_indisponivel
                                      ELSE textid ).
  ENDMETHOD.

ENDCLASS.
