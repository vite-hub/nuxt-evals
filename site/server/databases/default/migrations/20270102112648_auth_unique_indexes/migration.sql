-- One row per sign-in account, membership and passkey, plus the table and columns this ViteHub version reads. Drizzle Kit
-- also dropped the unused admin columns of user and session, whose `role` a trigger still reads, and added ordinary
-- indexes; those are left out.
CREATE TABLE `workspace_history_partitions` (
	`parent` text NOT NULL,
	`partition` text NOT NULL,
	`workspace` text NOT NULL UNIQUE,
	CONSTRAINT `workspace_history_partitions_pk` PRIMARY KEY(`parent`, `partition`)
);
--> statement-breakpoint
ALTER TABLE `oauth_access_token` ADD `grant_id` text;
--> statement-breakpoint
ALTER TABLE `oauth_access_token` ADD `act` text;
--> statement-breakpoint
ALTER TABLE `oauth_access_token` ADD `access_token_claims` text;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `id_token_signed_response_alg` text;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `sector_identifier` text;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `expires_at` integer;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `frontchannel_logout_uri` text;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `frontchannel_logout_session_required` integer;
--> statement-breakpoint
ALTER TABLE `oauth_client` ADD `require_pushed_authorization_requests` integer DEFAULT false;
--> statement-breakpoint
ALTER TABLE `oauth_refresh_token` ADD `grant_id` text;
--> statement-breakpoint
ALTER TABLE `oauth_refresh_token` ADD `acr` text;
--> statement-breakpoint
ALTER TABLE `oauth_refresh_token` ADD `amr` text;
--> statement-breakpoint
ALTER TABLE `oauth_resource` ADD `access_token_format` text;
--> statement-breakpoint
DROP INDEX IF EXISTS `member_userId_idx`;
--> statement-breakpoint
DROP INDEX IF EXISTS `passkey_credentialID_idx`;
--> statement-breakpoint
CREATE UNIQUE INDEX `account_providerId_accountId_uidx` ON `account` (`provider_id`,`account_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `member_userId_organizationId_uidx` ON `member` (`user_id`,`organization_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `passkey_credentialID_uidx` ON `passkey` (`credential_id`);
