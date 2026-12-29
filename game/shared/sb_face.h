//=============================================================================//
//
// Purpose: faces posed by Lua. A flex controller or an eye target that a script
// set stays as set: the AI, scenes and the client's own lip movement leave it
// alone until the script lets go of it.
//
//=============================================================================//

#ifndef SB_FACE_H
#define SB_FACE_H
#ifdef _WIN32
#pragma once
#endif

#include "studio.h"

struct SandboxFace_t
{
	CBaseHandle	m_hEntity;
	int			m_nModelIndex;		// another model has other controllers
	bool		m_bHeld[ MAXSTUDIOFLEXCTRL ];
	float		m_flWeight[ MAXSTUDIOFLEXCTRL ];	// between the controller's min and max
	bool		m_bEyes;
	Vector		m_vecEyes;			// in the world
};

// NULL if no script poses this one
SandboxFace_t *SB_GetFace( CBaseEntity *pEntity );

#ifdef CLIENT_DLL
// the weights and the eye target of a prop_ragdoll as the server sent them,
// NULL if it is something else
float *SB_RagdollFlexWeights( CBaseEntity *pEntity );
#endif

#endif // SB_FACE_H
