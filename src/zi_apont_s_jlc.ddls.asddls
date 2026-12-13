@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Apontamento unmanaged save - interface'
@Metadata.allowExtensions: true
define root view entity ZI_APONT_S_JLC
  as select from ztapleg_jlc
{
  key apont_id        as ApontId,
      data_apont      as DataApont,
      projeto         as Projeto,
      descricao       as Descricao,
      horas           as Horas,
      -- O legado grava o timestamp na própria classe (save); a anotação
      -- só informa ao RAP/OData qual campo é o etag de alteração.
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at as LastChangedAt
}
