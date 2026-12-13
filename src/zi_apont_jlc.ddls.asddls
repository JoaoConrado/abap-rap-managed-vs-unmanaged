@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Apontamento managed - interface'
@Metadata.allowExtensions: true
define root view entity ZI_APONT_JLC
  as select from ztapont_jlc
{
  key apont_uuid            as ApontUuid,
      data_apont            as DataApont,
      projeto               as Projeto,
      descricao             as Descricao,
      horas                 as Horas,
      @Semantics.user.createdBy: true
      created_by            as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at            as CreatedAt,
      @Semantics.user.localInstanceLastChangedBy: true
      local_last_changed_by as LocalLastChangedBy,
      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      local_last_changed_at as LocalLastChangedAt,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at       as LastChangedAt
}
