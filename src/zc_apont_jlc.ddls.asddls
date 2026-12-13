@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Apontamento managed - projecao'
@Metadata.allowExtensions: true
@Search.searchable: true
define root view entity ZC_APONT_JLC
  provider contract transactional_query
  as projection on ZI_APONT_JLC
{
  key ApontUuid,
      DataApont,
      @Search.defaultSearchElement: true
      Projeto,
      @Search.defaultSearchElement: true
      Descricao,
      Horas,
      CreatedBy,
      CreatedAt,
      LocalLastChangedBy,
      LocalLastChangedAt,
      LastChangedAt
}
