"! Contrato do "sistema legado" de apontamentos, no estilo de uma BAPI:
"! operações sobre um buffer próprio e um save( ) que grava sem COMMIT WORK.
"! Quem usa depende desta interface, não da classe (injeção de dependência).
INTERFACE zif_apont_legado_jlc PUBLIC.

  TYPES ty_id TYPE ztapleg_jlc-apont_id.

  TYPES:
    BEGIN OF ty_dados,
      apont_id        TYPE ztapleg_jlc-apont_id,
      data_apont      TYPE ztapleg_jlc-data_apont,
      projeto         TYPE ztapleg_jlc-projeto,
      descricao       TYPE ztapleg_jlc-descricao,
      horas           TYPE ztapleg_jlc-horas,
      last_changed_at TYPE ztapleg_jlc-last_changed_at,
    END OF ty_dados.

  "! Flags por campo, como as estruturas ...X das BAPIs: só o que vier
  "! marcado é alterado no update.
  TYPES:
    BEGIN OF ty_controle,
      data_apont TYPE abap_bool,
      projeto    TYPE abap_bool,
      descricao  TYPE abap_bool,
      horas      TYPE abap_bool,
    END OF ty_controle.

  TYPES:
    BEGIN OF ty_mensagem,
      tipo  TYPE c LENGTH 1,
      texto TYPE string,
    END OF ty_mensagem.
  TYPES tt_mensagens TYPE STANDARD TABLE OF ty_mensagem WITH NON-UNIQUE DEFAULT KEY.

  CONSTANTS gc_tipo_erro TYPE c LENGTH 1 VALUE 'E'.

  "! Próximo número livre: maior entre banco, buffer e o último já reservado, + 1.
  METHODS get_next_id
    RETURNING VALUE(rv_id) TYPE ty_id.

  "! Inclui no buffer. Sem apont_id, o número é gerado aqui. Sem
  "! last_changed_at, o timestamp é gerado aqui (vale também para o update).
  METHODS create
    IMPORTING is_dados     TYPE ty_dados
    EXPORTING et_mensagens TYPE tt_mensagens
    RETURNING VALUE(rv_id) TYPE ty_id.

  METHODS update
    IMPORTING is_dados     TYPE ty_dados
              is_controle  TYPE ty_controle
    EXPORTING et_mensagens TYPE tt_mensagens.

  METHODS delete
    IMPORTING iv_id        TYPE ty_id
    EXPORTING et_mensagens TYPE tt_mensagens.

  "! Lê do buffer e, se não estiver lá, do banco. Não encontrado = estrutura inicial.
  METHODS read
    IMPORTING iv_id           TYPE ty_id
    RETURNING VALUE(rs_dados) TYPE ty_dados.

  "! Grava o buffer no banco. NÃO faz COMMIT WORK: quem comita é o chamador
  "! (no RAP, o próprio framework depois da fase de save).
  METHODS save.

  "! Descarta o buffer (equivale a um rollback do que não foi gravado).
  METHODS initialize.

ENDINTERFACE.
