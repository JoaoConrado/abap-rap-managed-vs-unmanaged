*----------------------------------------------------------------------*
* Variante C - managed with unmanaged save sobre o MESMO legado da B.
* Fase de interação: o framework faz CRUD e buffer sozinho (como na A).
* O código só entra na numeração, no lock e nas validações. As validações
* repetem as regras do legado para que nada chegue recusável ao save.
* Fase de save: save_modified recebe o que mudou e repassa ao legado.
*----------------------------------------------------------------------*
CLASS lhc_apontamento DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Apontamento RESULT result.

    METHODS earlynumbering_create FOR NUMBERING
      IMPORTING entities FOR CREATE Apontamento.

    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK Apontamento.

    METHODS validarhoras FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarHoras.

    METHODS validardata FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarData.

    METHODS validarprojeto FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarProjeto.

    METHODS validaridlivre FOR VALIDATE ON SAVE
      IMPORTING keys FOR Apontamento~validarIdLivre.
ENDCLASS.

CLASS lhc_apontamento IMPLEMENTATION.

  METHOD get_global_authorizations.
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

  METHOD earlynumbering_create.
    " O número sai do number range do legado já na criação (early). Número
    " pedido e não gravado (create descartado, validação recusou) vira buraco
    " na sequência; late numbering evitaria isso, ver README.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT entities INTO DATA(ls_entity).
      IF ls_entity-ApontId IS NOT INITIAL.
        " Chave já informada (ex.: chamada interna): só devolve.
        APPEND VALUE #( %cid    = ls_entity-%cid
                        ApontId = ls_entity-ApontId ) TO mapped-apontamento.
        CONTINUE.
      ENDIF.

      TRY.
          APPEND VALUE #( %cid    = ls_entity-%cid
                          ApontId = lo_legado->get_next_id( ) ) TO mapped-apontamento.
        CATCH zcx_apont_legado_jlc INTO DATA(lx_numero).
          " Intervalo não mantido ou esgotado: recusa só este create.
          APPEND VALUE #( %cid        = ls_entity-%cid
                          %fail-cause = if_abap_behv=>cause-unspecific ) TO failed-apontamento.
          APPEND VALUE #( %cid = ls_entity-%cid
                          %msg = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                              number   = zif_apont_legado_jlc=>gc_msg-sem_numero
                                              severity = if_abap_behv_message=>severity-error
                                              v1       = lx_numero->mv_v1 ) ) TO reported-apontamento.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD lock.
    " Mesmo lock da variante B: sem persistent table o managed não sabe o
    " que travar, então o BDEF declara "lock master unmanaged".
    TRY.
        DATA(lo_lock) = cl_abap_lock_object_factory=>get_instance( iv_name = 'EZAPLEG_JLC' ).
      CATCH cx_abap_lock_failure INTO DATA(lx_falha).
        RAISE SHORTDUMP lx_falha.
    ENDTRY.

    LOOP AT keys INTO DATA(ls_key).
      TRY.
          lo_lock->enqueue(
            it_parameter = VALUE #( ( name  = 'APONT_ID'
                                      value = REF #( ls_key-ApontId ) ) ) ).
        CATCH cx_abap_foreign_lock.
          APPEND VALUE #( %tky        = ls_key-%tky
                          %fail-cause = if_abap_behv=>cause-locked ) TO failed-apontamento.
          APPEND VALUE #( %tky = ls_key-%tky
                          %msg = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                              number   = zif_apont_legado_jlc=>gc_msg-bloqueado
                                              severity = if_abap_behv_message=>severity-error ) ) TO reported-apontamento.
        CATCH cx_abap_lock_failure INTO lx_falha.
          RAISE SHORTDUMP lx_falha.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD validarhoras.
    " Validação no BO (fase de interação/save do RAP), não no legado: assim o
    " erro volta como mensagem RAP antes de chegar em save_modified.
    READ ENTITIES OF zi_apont_s_jlc IN LOCAL MODE
      ENTITY Apontamento
        FIELDS ( Horas ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_apont).

    LOOP AT lt_apont INTO DATA(ls_apont)
         WHERE Horas <= 0 OR Horas > 24.
      APPEND VALUE #( %tky = ls_apont-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky           = ls_apont-%tky
                      %msg           = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                                    number   = zif_apont_legado_jlc=>gc_msg-horas_invalidas
                                                    severity = if_abap_behv_message=>severity-error )
                      %element-Horas = if_abap_behv=>mk-on ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

  METHOD validardata.
    " Só a regra do legado (data obrigatória). A data futura que a variante A
    " recusa não é regra do legado, então não entra aqui.
    READ ENTITIES OF zi_apont_s_jlc IN LOCAL MODE
      ENTITY Apontamento
        FIELDS ( DataApont ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_apont).

    LOOP AT lt_apont INTO DATA(ls_apont) WHERE DataApont IS INITIAL.
      APPEND VALUE #( %tky = ls_apont-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky               = ls_apont-%tky
                      %msg               = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                                        number   = zif_apont_legado_jlc=>gc_msg-data_vazia
                                                        severity = if_abap_behv_message=>severity-error )
                      %element-DataApont = if_abap_behv=>mk-on ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

  METHOD validarprojeto.
    READ ENTITIES OF zi_apont_s_jlc IN LOCAL MODE
      ENTITY Apontamento
        FIELDS ( Projeto ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_apont).

    LOOP AT lt_apont INTO DATA(ls_apont) WHERE Projeto IS INITIAL.
      APPEND VALUE #( %tky = ls_apont-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky             = ls_apont-%tky
                      %msg             = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                                      number   = zif_apont_legado_jlc=>gc_msg-projeto_vazio
                                                      severity = if_abap_behv_message=>severity-error )
                      %element-Projeto = if_abap_behv=>mk-on ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

  METHOD validaridlivre.
    " O legado recusa create com id que já existe no banco. Com number range
    " isso só acontece se o intervalo começar abaixo de um id já gravado, mas
    " a regra é do legado e precisa ser barrada aqui, não em save_modified.
    " Nesta fase o buffer do legado está vazio, então read( ) olha o banco.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT keys INTO DATA(ls_key).
      IF lo_legado->read( ls_key-ApontId ) IS INITIAL.
        CONTINUE.
      ENDIF.
      APPEND VALUE #( %tky = ls_key-%tky ) TO failed-apontamento.
      APPEND VALUE #( %tky = ls_key-%tky
                      %msg = new_message( id       = zif_apont_legado_jlc=>gc_msgid
                                          number   = zif_apont_legado_jlc=>gc_msg-ja_existe
                                          severity = if_abap_behv_message=>severity-error
                                          v1       = |{ ls_key-ApontId }| ) ) TO reported-apontamento.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* Saver. Em "managed with unmanaged save" o framework já resolveu buffer,
* validações e numeração; save_modified só recebe o resultado final
* (create / update / delete) e entrega ao legado.
*----------------------------------------------------------------------*
CLASS lsc_zi_apont_s_jlc DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified    REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.

  PRIVATE SECTION.
    "! Recusa do legado em save_modified: não deveria acontecer, porque as
    "! validações on save já barraram tudo que ele recusa. Se acontecer, é
    "! defeito (regra nova no legado sem validação no BO, registro mexido por
    "! fora). Não há FAILED nesta fase e REPORTED sozinho deixaria o commit
    "! seguir sem gravar; o dump derruba a LUW e nada é comitado pela metade.
    METHODS recusa_inesperada
      IMPORTING iv_id        TYPE zif_apont_legado_jlc=>ty_id
                it_mensagens TYPE zif_apont_legado_jlc=>tt_mensagens.
ENDCLASS.

CLASS lsc_zi_apont_s_jlc IMPLEMENTATION.

  METHOD save_modified.
    DATA(lo_legado) = zcl_apont_legado_jlc=>get_instance( ).

    LOOP AT create-apontamento INTO DATA(ls_criar).
      " O id já veio da numeração early; o legado aceita id informado.
      lo_legado->create(
        EXPORTING is_dados     = VALUE #( apont_id   = ls_criar-ApontId
                                          data_apont = ls_criar-DataApont
                                          projeto    = ls_criar-Projeto
                                          descricao  = ls_criar-Descricao
                                          horas      = ls_criar-Horas
                                          " etag que o managed já devolveu ao consumidor
                                          last_changed_at = ls_criar-LastChangedAt )
        IMPORTING et_mensagens = DATA(lt_msg) ).
      recusa_inesperada( iv_id = ls_criar-ApontId it_mensagens = lt_msg ).
    ENDLOOP.

    LOOP AT update-apontamento INTO DATA(ls_alterar).
      " Só os campos com %control ligado vieram alterados.
      lo_legado->update(
        EXPORTING is_dados     = VALUE #( apont_id   = ls_alterar-ApontId
                                          data_apont = ls_alterar-DataApont
                                          projeto    = ls_alterar-Projeto
                                          descricao  = ls_alterar-Descricao
                                          horas      = ls_alterar-Horas
                                          last_changed_at = ls_alterar-LastChangedAt )
                  is_controle  = VALUE #( data_apont = xsdbool( ls_alterar-%control-DataApont = if_abap_behv=>mk-on )
                                          projeto    = xsdbool( ls_alterar-%control-Projeto   = if_abap_behv=>mk-on )
                                          descricao  = xsdbool( ls_alterar-%control-Descricao = if_abap_behv=>mk-on )
                                          horas      = xsdbool( ls_alterar-%control-Horas     = if_abap_behv=>mk-on ) )
        IMPORTING et_mensagens = lt_msg ).
      recusa_inesperada( iv_id = ls_alterar-ApontId it_mensagens = lt_msg ).
    ENDLOOP.

    LOOP AT delete-apontamento INTO DATA(ls_eliminar).
      lo_legado->delete( EXPORTING iv_id        = ls_eliminar-ApontId
                         IMPORTING et_mensagens = lt_msg ).
      recusa_inesperada( iv_id = ls_eliminar-ApontId it_mensagens = lt_msg ).
    ENDLOOP.

    " Grava o buffer do legado. Sem COMMIT WORK: o RAP comita depois.
    " Linha que sumiu do banco por fora também é defeito nesta fase.
    TRY.
        lo_legado->save( ).
      CATCH zcx_apont_legado_jlc INTO DATA(lx_erro).
        RAISE SHORTDUMP lx_erro.
    ENDTRY.
  ENDMETHOD.

  METHOD recusa_inesperada.
    IF it_mensagens IS INITIAL.
      RETURN.
    ENDIF.
    RAISE SHORTDUMP NEW zcx_apont_legado_jlc( textid = zcx_apont_legado_jlc=>recusado_no_save
                                              iv_v1  = |{ iv_id }| ).
  ENDMETHOD.

  METHOD cleanup_finalize.
    " Chamado quando a fase de finalize (validações, determinações) recusa o
    " save. A transação RAP continua viva e o consumidor pode corrigir e
    " salvar de novo, então nada do que o RAP considera vivo pode sumir.
    " Desfaz-se só o que o finalize alterou, e aqui ele não alterou nada fora
    " do buffer do framework: o buffer do legado só é preenchido dentro de
    " save_modified, e o número do number range não volta (vira buraco).
  ENDMETHOD.

ENDCLASS.
