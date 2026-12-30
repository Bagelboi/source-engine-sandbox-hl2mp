//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: Triggers whose behaviour is in lua/entities (from HL2: Sandbox).
//
//=============================================================================//

#ifndef BASESCRIPTEDTRIGGER_H
#define BASESCRIPTEDTRIGGER_H
#ifdef _WIN32
#pragma once
#endif

#include "triggers.h"

class CBaseScriptedTrigger : public CBaseTrigger
{
	DECLARE_CLASS( CBaseScriptedTrigger, CBaseTrigger );
public:
	void ScriptedThink( void );
	void Spawn( void );
	virtual void UpdateOnRemove( void );

	virtual bool PassesTriggerFilters( CBaseEntity *pOther );
	virtual void StartTouch( CBaseEntity *pOther );
	virtual void Touch( CBaseEntity *pOther );
	virtual void EndTouch( CBaseEntity *pOther );

	DECLARE_DATADESC();
};

void RegisterScriptedTrigger( const char *szClassname );

#endif // BASESCRIPTEDTRIGGER_H
