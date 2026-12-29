//=============================================================================//
//
// Purpose: the hl2sb effects (models without physics that stay where they are
// put), as the physics gun sees them. Each DLL has its own list.
//
//=============================================================================//

#ifndef SB_EFFECTS_H
#define SB_EFFECTS_H

// the effect whose origin is aimed at, no further than maxDistance, or NULL.
// pDistance: how far along the view it is.
CBaseEntity *SB_AimedEffect( const Vector &start, const Vector &forward, float maxDistance, float *pDistance );
bool SB_IsEffect( CBaseEntity *pEntity );

// how near the line of view has to pass an origin that far away
inline bool SB_AimsAt( const Vector &start, const Vector &forward, const Vector &origin, float *pDistance )
{
	float along = DotProduct( origin - start, forward );
	if ( along <= 0 || ( origin - ( start + forward * along ) ).Length() > MAX( 8.0f, along * 0.025f ) )
		return false;
	*pDistance = along;
	return true;
}

#endif // SB_EFFECTS_H
