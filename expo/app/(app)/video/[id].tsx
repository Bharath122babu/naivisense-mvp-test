import React, {useEffect,useState} from 'react';
import {Platform, Text, View} from 'react-native';
import {useLocalSearchParams} from 'expo-router';
import {useEvent} from 'expo';
import {useVideoPlayer, VideoView} from 'expo-video';
import {useAuth} from '../../../src/auth/AuthProvider';
import {api, sessionStorage} from '../../../src/api/session';
import {asMessage} from '../../../src/api/client';
import {parsePrivateVideoMetadata} from '../../../src/api/protectedVideo';
import {Action, Empty, Heading, InlineError, Panel, Screen, styles} from '../../../src/components/Ui';

export default function ProtectedVideo(){
 const {id:raw}=useLocalSearchParams<{id:string}>();const {state}=useAuth();
 const videoId=typeof raw==='string'&&/^[a-f\d]{24}$/i.test(raw)?raw:'';
 const accountId=state.user?._id??state.user?.id??'';
 const player=useVideoPlayer(null);
 const {isPlaying}=useEvent(player,'playingChange',{isPlaying:player.playing});
 const [generation,setGeneration]=useState(0);const [busy,setBusy]=useState(true);
 const [ready,setReady]=useState(false);const [title,setTitle]=useState('Protected video');const [error,setError]=useState<string|null>(null);
 useEffect(()=>{
   let cancelled=false;
   const current=()=>!cancelled && api.currentUserId===accountId;
   setBusy(true);setReady(false);setError(null);
   async function load(){
     try{
       if(!videoId || !accountId) throw Error('Please sign in and select a valid video.');
       if(Platform.OS==='web') throw Error('Private video playback needs the Android or iOS app.');
       // Metadata request refreshes an expired bearer session before native video playback.
       const value=await api.get<unknown>(`/videos/${videoId}`);
       if(!current())return;
       const video=parsePrivateVideoMetadata(api.baseUrl,videoId,value);
       const saved=await sessionStorage.read();
       if(!current() || !saved || saved.userId!==accountId || !saved.accessToken) throw Error('Please sign in again to view this video.');
       // Headers are supported by expo-video on native Android/iOS, not on web. Do not cache clinical videos.
       await player.replaceAsync({uri:video.uri,headers:{Authorization:`Bearer ${saved.accessToken}`},useCaching:false});
       if(!current()){player.pause();return;}
       setTitle(video.title);setReady(true);
     }catch(e){if(!cancelled)setError(e instanceof Error&&e.message.includes('protected video')?e.message:
       'Could not play this protected video. Check access and connection, then retry.');}
     finally{if(!cancelled)setBusy(false);}
   }
   void load();
   return ()=>{cancelled=true;player.pause();};
 },[videoId,accountId,generation,player]);
 if(!videoId)return <Screen><Heading title="Video"/><Empty title="Invalid video identifier"/></Screen>;
 return <Screen><Heading eyebrow="Private media" title={title}
   description="Clinical video is streamed using your authenticated session. Do not share screen recordings or access links."/>
   {busy&&<Panel><Text style={styles.body}>Loading protected video…</Text></Panel>}
   <InlineError message={error}/>
   {ready&&!error&&<View>
     <VideoView player={player} style={{width:'100%',aspectRatio:16/9,backgroundColor:'#101820',borderRadius:12}}
       nativeControls fullscreenOptions={{enable:true}} contentFit="contain" allowsPictureInPicture={false}/>
     <Action label={isPlaying?'Pause video':'Play video'} onPress={()=>isPlaying?player.pause():player.play()}/>
   </View>}
   <Action secondary label="Reload and renew video access" onPress={()=>{player.pause();setGeneration(i=>i+1);}}/>
 </Screen>;
}
