# Documentation Aspire IdentityServer

Cette documentation décrit le paramétrage de la version `11.7.1`, sur .NET 10 et .NET 11 et Aspire 17.0.0 ou ultérieur.

Le [changelog](../CHANGELOG.md) dit ce que chaque version apporte et laquelle est publiée. Consulte la [compatibilité .NET 10 / .NET 11](compatibilite-dotnet.md) pour les frameworks pris en charge et la politique de support de Duende.

L'intégration permet de simuler plusieurs fournisseurs OAuth/OIDC indépendants dans un AppHost de développement ou de tests. Duende IdentityServer exécute les protocoles dans des processus .NET locaux.

## Guides

| Page | Contenu |
| --- | --- |
| [Démarrage](demarrage.md) | Prérequis, installation des packages, premier AppHost et lancement des exemples. |
| [Compatibilité .NET 10 / .NET 11](compatibilite-dotnet.md) | Cibles des packages, SDK, runtime du fournisseur et audit de migration. |
| [Fournisseurs et ressources API](fournisseurs.md) | IDP, utilisateurs, scopes, audiences, isolation et configuration du serveur. |
| [Clients et authentification](clients.md) | Authorization code, client credentials, PKCE, secrets, clés privées et redirections. |
| [JWK privée Base64](jwk-base64.md) | Génération/import RSA, configurations BFF et CC Xp/Capa, migration depuis PEM et encodage Kubernetes. |
| [Token Exchange](token-exchange.md) | Échange utilisateur → client machine, sur le même IdP ou entre deux IdP par confiance explicite. |
| [Projections de configuration](projections.md) | Champs injectés, exemples JSON, variables d'environnement, mapping personnalisé et plusieurs composants. |
| [Intégration des consommateurs](integration.md) | Lecture des options, validation JWT dans une API, handler OIDC, BFF, React et demandes de tokens. |
| [Tests d'intégration](tests.md) | Package `Testing` : jetons d'utilisateurs de test sans navigateur, jetons machine et options résolues dans `DistributedApplicationTestingBuilder`. |
| [Kubernetes et déploiement](kubernetes.md) | Contrat de configuration d'un consommateur, ConfigMap, Secret, YAML et limites de publication. |
| [Référence de l'API](reference.md) | Signatures, valeurs par défaut, propriétés, validations et paramètres non exposés. |
| [Développement et dépannage](developpement.md) | Tests, packages, CI, erreurs courantes et préparation d'une publication. |
| [Publication NuGet](publication.md) | Tags SemVer, publication automatique, identité de l'organisation et réservation du préfixe. |

## Parcours conseillés

- Pour démarrer : [installation](demarrage.md), puis [fournisseurs](fournisseurs.md) et [clients](clients.md).
- Pour brancher une application existante : [projections](projections.md), puis [intégration](integration.md).
- Pour confier l'intégration à un assistant IA : [le skill à installer dans ton projet](demarrage.md#avec-un-assistant-ia).
- Pour comprendre la correspondance avec Kubernetes : [projections](projections.md), puis [Kubernetes](kubernetes.md).
- Pour contribuer ou publier un package : [référence](reference.md), puis [développement](developpement.md).

Les exemples partiels indiquent les variables ou ressources déjà déclarées qu'ils supposent. Les valeurs entre `<...>` sont des marqueurs de documentation. Les exemples Kubernetes utilisent des adresses fictives et ne constituent pas un déploiement de l'IDP fourni par ce projet.

## Périmètre de cette version

| Fonction | État |
| --- | --- |
| Plusieurs IDP indépendants, HTTPS, utilisateurs de test | Implémenté. |
| Authorization code, PKCE, client credentials | Implémenté. |
| Secrets et assertions RSA/RS256 `private_key_jwt` | Implémenté. |
| Scopes, ressources API, audiences et projections | Implémenté. |
| Helper d'assertion et exemple ASP.NET Core OIDC | Implémenté. |
| Token Exchange local, sélection des informations utilisateur | Implémenté. Voir le [guide](token-exchange.md). |
| Claims de profil des utilisateurs de test, scopes d'identité personnalisés, refresh tokens (`offline_access`), Token Exchange par délégation | Implémenté. Voir [les fournisseurs](fournisseurs.md) et [le guide](token-exchange.md#scopes-choisis-par-le-client-machine). |
| SPA (CORS), durées de vie des jetons par client, callbacks littéraux, déconnexion back-channel et front-channel, clé de signature stable pendant l'exécution de l'AppHost | Disponible depuis `11.1.0`. Voir [les clients](clients.md) et [l'intégration](integration.md). |
| Token Exchange entre deux IdP | Disponible depuis `11.1.0` : [confiance directionnelle explicite](token-exchange.md#entre-deux-idp) ; [état des critères](roadmap/token-exchange-cross-idp.md). |
| MFA simulée, demandée par `acr_values` | Disponible depuis `11.3.0`. Voir [les fournisseurs](fournisseurs.md#mfa-simulée). |
| Inscription par `prompt=create` | Disponible depuis `11.4.0`. Voir [les fournisseurs](fournisseurs.md#inscription-promptcreate). |
| Token Exchange sans `audience`, déduite des scopes | Disponible depuis `11.5.0`. Voir [le guide](token-exchange.md#résultat-et-limites). |
| Claims utilisateur dans l'objet `act` d'un jeton échangé | Disponible depuis `11.6.0`. Voir [le guide](token-exchange.md#reproduire-le-format-act-dun-autre-fournisseur). |
| Adaptateur automatique Duende BFF | Non fourni. Le BFF configure sa bibliothèque avec les valeurs projetées. |
| Utilisateurs persistants, fédération | Hors périmètre de cette intégration. |
| Déploiement du fournisseur sur Kubernetes ou en production | Non pris en charge ; publication Aspire refusée. |
| Benchmark comparatif face à Keycloak | Non réalisé. |

La CI valide chaque PR sous Windows et Linux ; macOS n'en fait pas partie. Le résultat d'une révision se lit dans son exécution GitHub Actions. Voir [les vérifications](developpement.md#exécuter-les-tests).

[Retour au README du projet](../README.md)
