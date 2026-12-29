import React from 'react';
import {
  ActivityIndicator,
  Animated,
  Easing,
  Image,
  StyleSheet,
  Switch,
  Text,
  View,
} from 'react-native';
import MapView, {Marker} from 'react-native-maps';
import blinkGif from './assets/blink.gif';

const LATITUDE = 37.78825;
const LONGITUDE = -122.4324;

/**
 * Animations inside custom markers. The GIF and the JS-driven bar should
 * always play. On iOS with Google Maps, the native-driven bar and the spinner
 * should play only with tracksViewAnimations on. Everywhere else, all of them
 * should always play.
 */
export default function AnimatedMarkerViews({provider}: any) {
  const [tracksViewAnimations, setTracksViewAnimations] = React.useState(true);
  const nativeRotation = useRotation(true);
  const jsRotation = useRotation(false);

  const items = [
    {
      title: 'Native driver',
      content: (
        <Animated.View
          style={[styles.bar, {transform: [{rotate: nativeRotation}]}]}
        />
      ),
    },
    {title: 'Spinner', content: <ActivityIndicator color="white" />},
    {
      title: 'JS driver',
      content: (
        <Animated.View
          style={[styles.bar, {transform: [{rotate: jsRotation}]}]}
        />
      ),
    },
    {title: 'GIF', content: <Image source={blinkGif} style={styles.image} />},
  ];

  return (
    <View style={StyleSheet.absoluteFill}>
      <MapView
        provider={provider}
        style={StyleSheet.absoluteFill}
        initialRegion={{
          latitude: LATITUDE,
          longitude: LONGITUDE,
          latitudeDelta: 0.08,
          longitudeDelta: 0.04,
        }}>
        {items.map(({title, content}, index) => (
          <Marker
            key={title}
            coordinate={{
              latitude: LATITUDE + 0.02 - index * 0.012,
              longitude: LONGITUDE,
            }}
            tracksViewAnimations={tracksViewAnimations}>
            <View style={styles.marker}>
              {content}
              <Text style={styles.title}>{title}</Text>
            </View>
          </Marker>
        ))}
      </MapView>
      <View style={styles.controls}>
        <Text>tracksViewAnimations</Text>
        <Switch
          testID="tracksViewAnimations"
          value={tracksViewAnimations}
          onValueChange={setTracksViewAnimations}
        />
      </View>
    </View>
  );
}

/** Turns around once per second, forever */
function useRotation(useNativeDriver: boolean) {
  const [progress] = React.useState(() => new Animated.Value(0));
  React.useEffect(() => {
    const animation = Animated.loop(
      Animated.timing(progress, {
        toValue: 1,
        duration: 1000,
        easing: Easing.linear,
        useNativeDriver,
      }),
    );
    animation.start();
    return () => animation.stop();
  }, [progress, useNativeDriver]);
  return progress.interpolate({
    inputRange: [0, 1],
    outputRange: ['0deg', '360deg'],
  });
}

const styles = StyleSheet.create({
  marker: {
    width: 110,
    height: 60,
    borderRadius: 8,
    backgroundColor: '#3366cc',
    alignItems: 'center',
    justifyContent: 'space-evenly',
  },
  title: {
    color: 'white',
    fontSize: 12,
  },
  bar: {
    width: 28,
    height: 6,
    marginVertical: 11,
    backgroundColor: 'yellow',
  },
  image: {
    width: 28,
    height: 28,
  },
  controls: {
    position: 'absolute',
    bottom: 40,
    alignSelf: 'center',
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    padding: 12,
    borderRadius: 12,
    backgroundColor: 'rgba(255,255,255,0.9)',
  },
});
