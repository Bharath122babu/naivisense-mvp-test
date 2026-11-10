import React from 'react';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {api} from '../../src/api/session';
import {recordId} from '../../src/data/domain';
import {useRemote} from '../../src/hooks/useRemote';
import {Action,Empty,Heading,LoadState,Panel,RecordRow,Screen} from '../../src/components/Ui';
export default function ClinicalVideos(){
 const router=useRouter();const {childId:raw}=useLocalSearchParams<{childId?:string}>();
 const childId=typeof raw==='string'&&/^[a-f\d]{24}$/i.test(raw)?raw:'';
 const videos=useRemote<Record<string,unknown>[]>(()=>api.get('/videos',childId?{childId}:undefined),[childId]);
 return <Screen><Heading title="Clinical videos" eyebrow="Private media"
   description="Only recordings approved for your access are listed. Playback requires a valid session."/>
   <Action secondary label="Refresh video list" onPress={()=>void videos.reload()}/>
   <LoadState loading={videos.loading} error={videos.error} retry={()=>void videos.reload()}>
     {videos.data?.length?videos.data.map((video,i)=><Panel key={recordId(video)||i}>
       <RecordRow title={String(video.title??'Clinical video')} description={String(video.category??'Video')}
         onPress={()=>{const id=recordId(video);if(/^[a-f\d]{24}$/i.test(id))router.push({pathname:'/(app)/video/[id]',params:{id}});}}/>
     </Panel>):<Empty title="No accessible videos" detail="Only recordings allowed by the backend will appear."/>}
   </LoadState>
 </Screen>;
}
