@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Apontamento unmanaged save - projecao'
@Metadata.allowExtensions: true
@Search.searchable: true
define root view entity ZC_APONT_S_JLC
  provider contract transactional_query
  as projection on ZI_APONT_S_JLC
{
  key ApontId,
      DataApont,
      @Search.defaultSearchElement: true
      Projeto,
      @Search.defaultSearchElement: true
      Descricao,
      Horas,
      LastChangedAt
}
